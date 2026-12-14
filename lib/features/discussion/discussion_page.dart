import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config.dart';
import '../../core/design_tokens.dart';
import '../../core/logger.dart';
import '../../core/models.dart';
import '../../core/services/app_state.dart';
import '../../core/services/forum_service.dart';
import '../../core/utils.dart';
import '../../widgets/html_content.dart';
import '../../widgets/tag_chip.dart';
import '../../widgets/user_avatar.dart';
import '../compose/reply_page.dart';
import '../profile/user_page.dart';
import '../tags/tag_discussions_page.dart';
import 'edit_history_page.dart';
import 'image_viewer_page.dart';

/// 帖子详情页：标题 + 楼层列表。
class DiscussionPage extends StatefulWidget {
  const DiscussionPage({
    Key? key,
    required this.discussionId,
    this.initialTitle = '',
    this.initialPostNumber,
  }) : super(key: key);

  final String discussionId;
  final String initialTitle;

  /// 进入后自动定位到的楼层号（如来自通知）。
  final int? initialPostNumber;

  @override
  State<DiscussionPage> createState() => _DiscussionPageState();
}

class _DiscussionPageState extends State<DiscussionPage> {
  final List<Post> _posts = [];
  final ScrollController _scroll = ScrollController();
  final Map<int, GlobalKey> _keys = {};

  Discussion? _discussion;
  String _title = '';
  bool _loading = true;
  bool _loadingMore = false;
  bool _loadingEarlier = false;
  bool _hasMoreAfter = true;
  bool _hasMoreBefore = false;
  String? _error;
  int? _highlightFloor;
  int _currentFloor = 0;

  /// 正文大标题滚出视口后，顶栏才浮现标题，避免顶部标题重复。
  bool _showAppBarTitle = false;

  List<Reaction> _reactions = const [];
  final Set<String> _pendingVote = {};
  final Set<String> _pendingReact = {};
  final Set<String> _pendingDelete = {};

  /// 是否已完成首次进入时的阅读进度恢复（避免回复后刷新时又跳走）。
  bool _didInitialRestore = false;

  /// 上次持久化阅读进度的时间（节流用）。
  DateTime? _lastProgressSave;

  /// 服务端已确认的阅读楼层（Flarum 的 `lastReadPostNumber`）。
  int _serverReadFloor = 0;

  /// 读到过的最深楼层。进度只前进不后退，与论坛 Web 端一致：
  /// 向上翻回去再退出，不会把「已读到第几楼」改小。
  int _maxReadFloor = 0;

  /// 上次向服务端同步进度的时刻（节流用，写接口比写盘贵得多）。
  DateTime? _lastServerSync;

  /// 当前会话能否把进度写到服务端；游客只能存本地。
  bool _canSyncProgress = false;

  /// 当前用户对该主题的关注方式：null / follow / ignore。
  String? _subscription;
  bool _savingSubscription = false;

  /// 上次追踪视口楼层的时刻。
  ///
  /// `_updateCurrentFloor` 要对每个已渲染楼层做一次全局坐标换算，长贴里
  /// 有几百层，跟着每个滚动事件跑就是白白吃帧；150ms 一次足够定位进度。
  DateTime _lastFloorCheck = DateTime.fromMillisecondsSinceEpoch(0);

  /// 楼层号升序缓存。滚动事件里每次 `keys.toList()..sort()` 是纯浪费。
  List<int>? _floorOrder;

  /// 上一帧的滚动位置，用来识别「非手势」造成的位移。
  ///
  /// 用户手指滑动时偏移每帧只变一点；而 `jumpTo`、分页补偿、列表被整棵
  /// 换掉造成的偏移会在一帧里跨很大距离——用户说的「一直复位」就是它。
  double _lastScrollPixels = 0;

  /// 程序自己主动定位（jumpTo）时置位，避免把主动跳转误记成异常位移。
  bool _expectingJump = false;

  /// `_load()` 是否已经成功跑过至少一次。
  ///
  /// 不能用 `_posts.isEmpty` 判断「是不是首次加载」——`_ensureFloorLoaded`
  /// 换页时会先 clear() 再 addAll()，中间那一瞬 `_posts` 是空的；如果此时
  /// 恰好有刷新进来，就会误判成首次加载，把用户正在看的一整段楼层换成
  /// 另一段（日志里「楼层 1-21」18 秒后变成「楼层 148-187」就是这么来的）。
  bool _loadDone = false;

  /// 上一帧的列表总高度与楼层数，用来发现「数据没变但内容被顶走」。
  double _lastMaxExtent = 0;
  int _lastPostCount = 0;

  /// 首次加载并完成定位之前，禁止自动补前文。
  ///
  /// 刚进页面时 pixels 天然是 0，若不加这个开关，一进页面就会立刻触发
  /// 「加载更早」，把用户正在等待的首屏顶掉。
  bool _initialPositioned = false;

  /// 自动补前文失败后的冷却截止时间，避免停在顶部时每帧重试。
  DateTime _earlierCooldownUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _title = widget.initialTitle;
    _scroll.addListener(_onScroll);
    // 记录页面实例的建立。配合 dispose 的日志，能直接看出「复位」到底是
    // 滚动位置被改，还是整个页面被销毁重建——这两者现象相似但修法完全
    // 不同，之前就是在这里分不清而绕了远路。
    AppLogger.instance.i(
      'discussion_page',
      '页面创建 #$hashCode',
      detail: 'discussion=${widget.discussionId} '
          'initialPost=${widget.initialPostNumber ?? "-"}',
    );
    _load();
    _loadReactions();
    _loadTags();
  }

  Future<void> _loadReactions() async {
    try {
      final list = await ForumService.instance.getReactions();
      if (mounted) setState(() => _reactions = list);
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_loadReactions', e, s);
      // 表情列表加载失败不影响主体。
    }
  }

  /// 拉取全部标签，填充全局标签名称缓存，供「修改板块」等系统信息
  /// 解析出真实的中文板块名（事件帖子的响应本身不含标签对象）。
  Future<void> _loadTags() async {
    try {
      await ForumService.instance.getTags();
      if (mounted) setState(() {});
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_loadTags', e, s);
      // 标签缓存失败不影响主体。
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _canSyncProgress = context.read<AuthState>().isLoggedIn;
  }

  @override
  void dispose() {
    // 记录最终阅读位置：本地强制写盘跳过节流，服务端再补一次，
    // 避免「刚看完就退出」的那一段进度丢掉。
    AppLogger.instance.i(
      'discussion_page',
      '页面销毁 #$hashCode',
      detail: 'maxRead=$_maxReadFloor floor=$_currentFloor '
          'posts=${_posts.length}',
    );
    _persistProgress(_maxReadFloor, force: true);
    _syncServerProgress(_maxReadFloor, force: true);
    _scroll.dispose();
    super.dispose();
  }

  String get _progressKey => '${AppConfig.kReadProgressPrefix}${widget.discussionId}';

  /// 把进度写到服务端（Flarum 的 `lastReadPostNumber`）。
  ///
  /// 节流 5 秒 + 只提交更大的楼层：滚动时每帧都发请求既没必要，也会让
  /// 长贴的滚动被网络抖动带出卡顿。失败就回退标记，下次滚动再试。
  void _syncServerProgress(int floor, {bool force = false}) {
    if (!_canSyncProgress || floor <= 1 || floor <= _serverReadFloor) return;
    final now = DateTime.now();
    if (!force &&
        _lastServerSync != null &&
        now.difference(_lastServerSync!).inSeconds < 5) {
      return;
    }
    _lastServerSync = now;
    final previous = _serverReadFloor;
    _serverReadFloor = floor;
    ForumService.instance
        .saveReadProgress(widget.discussionId, floor)
        .catchError((Object _) {
      // 同步失败不影响阅读，回退后下次滚动会重新提交这一段。
      if (_serverReadFloor == floor) _serverReadFloor = previous;
    });
  }

  /// 持久化阅读进度（节流：楼层变化且距上次保存 >1.5s 才写盘）。
  Future<void> _persistProgress(int floor, {bool force = false}) async {
    if (floor <= 0) return;
    final now = DateTime.now();
    if (!force &&
        _lastProgressSave != null &&
        now.difference(_lastProgressSave!).inMilliseconds < 1500) {
      return;
    }
    _lastProgressSave = now;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_progressKey, floor);
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_persistProgress', e, s);
      // 忽略写盘失败。
    }
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    final pixels = position.pixels;

    // 诊断：只认「程序自己动了位置」，不认手势。
    //
    // 阈值不能按像素绝对值定：快速甩动（fling）时 8000px/s ÷ 60fps ≈ 133px
    // 一帧，完全正常，之前 120px 的阈值把正常惯性全记成了告警。
    // 真正有诊断价值的是 idle/ballistic 状态下位置的突变——那才是列表被
    // 重建、总高度重算把内容顶走的证据。
    final delta = pixels - _lastScrollPixels;
    _lastScrollPixels = pixels;
    final activity = position.activity.runtimeType.toString();
    final userDriven =
        activity == 'DragScrollActivity' || activity == 'BallisticScrollActivity';
    // 诊断必须覆盖手势期间。
    //
    // 旧条件要求 !userDriven，而「向上滑一下被弹回」恰恰发生在
    // BallisticScrollActivity 里——正是被排除的那一类，于是最该被
    // 记录的现象一条日志都没留下。
    //
    // 手势期间无法从 ScrollActivity 基类拿到速度（velocity 只在子类上），
    // 用固定阈值：正常 fling 一帧约 130px 以内，突跳会明显超过 200。
    final threshold = userDriven ? 200.0 : 120.0;
    if (delta.abs() > threshold && !_expectingJump) {
      AppLogger.instance.w(
        'scroll',
        userDriven ? '手势期突跳 ${delta.toStringAsFixed(0)}px'
                   : '空闲态位移 ${delta.toStringAsFixed(0)}px',
        detail: 'pixels=${pixels.toStringAsFixed(0)} '
            'max=${position.maxScrollExtent.toStringAsFixed(0)} '
            'posts=${_posts.length} '
            'first=${_posts.isNotEmpty ? _posts.first.number : "-"} '
            'floor=$_currentFloor '
            'activity=$activity',
      );
    }
    _expectingJump = false;

    // 总高度在数据没变的情况下突然缩小，是「列表把内容顶走」的铁证。
    // 正常惰性构建会让 max 缓慢增长，缩水只可能来自重建或估算漂移。
    final maxExtent = position.maxScrollExtent;
    if (_lastMaxExtent > 0 &&
        maxExtent < _lastMaxExtent - 400 &&
        _posts.length == _lastPostCount) {
      AppLogger.instance.w(
        'scroll',
        '列表总高度缩水 ${(_lastMaxExtent - maxExtent).toStringAsFixed(0)}px',
        detail: 'max $_lastMaxExtent → $maxExtent '
            'posts=${_posts.length}（未变）'
            'first=${_posts.isNotEmpty ? _posts.first.number : "-"} '
            'activity=$activity '
            'hasMoreBefore=$_hasMoreBefore',
      );
    }
    _lastMaxExtent = maxExtent;
    _lastPostCount = _posts.length;

    if (pixels >= position.maxScrollExtent - 400) {
      _loadMore();
    }
    // 滚到接近顶部时自动补前文，向上浏览不再需要手动点。
    //
    // 之前不敢自动加载，是因为旧补偿拿 maxScrollExtent 的差值当补偿量：
    // 网络往返期间用户往往已经继续上滑了几百像素，那段位移会被一起抹掉，
    // 表现为「往上滑一下又被弹回原处，像被卡住」。
    //
    // 现在补偿改成实测锚点——记录插入前第一层楼的屏幕位置，插入后同一层
    // 楼位移多少就把 pixels 反向修多少。它只抵消新内容撑开的高度，用户
    // 在这期间滑动的距离原样保留，所以滚动途中自动加载是安全的。
    //
    // 提前 600px 触发：网络通常 2-3 秒，等滑到顶再请求必然空窗。
    if (_hasMoreBefore &&
        _initialPositioned &&
        !_loadingEarlier &&
        !_loading &&
        _posts.isNotEmpty &&
        DateTime.now().isAfter(_earlierCooldownUntil) &&
        pixels < 600) {
      _loadEarlier();
    }
    // 正文标题（约 180px 区域）滚出后顶栏才显示标题，消除顶部重复。
    final shouldShow = pixels > 180;
    if (shouldShow != _showAppBarTitle && mounted) {
      setState(() => _showAppBarTitle = shouldShow);
    }
    _updateCurrentFloor();
  }

  /// 楼层号升序缓存，key 数量变化（翻页）时才重排。
  List<int> get _sortedFloors {
    final cached = _floorOrder;
    if (cached != null &&
        cached.length == _keys.length &&
        (cached.isEmpty || _keys.containsKey(cached.first))) {
      return cached;
    }
    return _floorOrder = _keys.keys.toList()..sort();
  }

  /// 追踪当前阅读进度所在的楼层（用于快速跳转面板显示 x / y 条）。
  ///
  /// 进度以「视口中心线」所在的楼层为准：中心线所在那一层才是用户真正在
  /// 看的楼层。旧实现按「楼层顶部一露进视口底边」就算已读，会把只露出
  /// 一个头的下一层提前记为已读，导致进度超前、退出重进时被带到更靠后的
  /// 位置。例外：已经滚到页面底部时，页尾内容已全部露出，此时把最深的
  /// 一层记为已读（否则中心线永远够不到短帖的最后几层，读不完）。
  void _updateCurrentFloor() {
    if (!_scroll.hasClients || !mounted) return;
    final now = DateTime.now();
    if (now.difference(_lastFloorCheck).inMilliseconds < 150) return;
    _lastFloorCheck = now;
    final position = _scroll.position;
    final viewportDim = position.viewportDimension;
    final viewportCtx = position.context.storageContext;
    final viewportBox = viewportCtx.findRenderObject() as RenderBox?;
    if (viewportBox == null || !viewportBox.attached) return;
    final viewportTop = viewportBox.localToGlobal(Offset.zero).dy;

    // 参考线：默认取视口中心；已贴底（内容不足一屏或已滚到最底）时取底边。
    final atBottom = position.maxScrollExtent <= 0 ||
        position.pixels >= position.maxScrollExtent - 1;
    final referenceY =
        viewportTop + (atBottom ? viewportDim : viewportDim / 2);

    int? current;
    int? deepest;
    final numbers = _sortedFloors;
    for (final n in numbers) {
      final ctx = _keys[n]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top <= referenceY) {
        current ??= n;
        deepest = n;
      }
    }
    if (current != null && current != _currentFloor) {
      // 只记录位置，不 setState：楼层变化在滚动时非常频繁，重建整页会让
      // 每个可见楼层把正文 HTML 重新解析一遍，这正是长文滚动卡顿的来源。
      _currentFloor = current;
    }
    if (deepest != null && deepest > _maxReadFloor) {
      _maxReadFloor = deepest;
      _persistProgress(deepest);
      _syncServerProgress(deepest);
    }
  }

  Future<void> _load() async {
    // 只在「首次加载」时显示整页转圈。
    //
    // 旧实现无论如何都置 _loading = true，而 _buildBody 在 _loading 为真
    // 时直接返回 Center(CircularProgressIndicator)，整个 ListView 被换掉，
    // 滚动位置随之清零。回复完成返回、下拉刷新等场景都会走 _load()，于是
    // 用户看到的就是「滑到中间、回了条消息、回来又被扔回第一楼」。
    // 已有内容时改为后台静默刷新，列表保持挂载，位置自然不动。
    // 用「跑过没有」而不是「列表空不空」判断：换页过程中列表会瞬时为空。
    final firstLoad = !_loadDone;
    AppLogger.instance.i(
      'discussion_page',
      firstLoad ? '_load 开始（首次）' : '_load 开始（静默刷新）',
      detail: 'posts=${_posts.length} '
          'first=${_posts.isNotEmpty ? _posts.first.number : "-"} '
          'pixels=${_scroll.hasClients ? _scroll.position.pixels.toStringAsFixed(0) : "-"}',
    );
    if (firstLoad) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else if (_error != null) {
      setState(() => _error = null);
    }
    // 回复后刷新时，以当前已阅读的楼层段为锚点，避免跳回第一页。
    final anchor =
        _didInitialRestore && _posts.isNotEmpty ? _posts.first.number : null;
    try {
      final results = await Future.wait([
        ForumService.instance.getDiscussion(widget.discussionId),
        SharedPreferences.getInstance(),
      ]);
      final discussion = results[0] as Discussion;
      final prefs = results[1] as SharedPreferences;
      final total = discussion.lastPostNumber;
      // 服务端进度是权威值：在网页端或别的设备读到第 30 楼，换到手机上
      // 也要能从 30 楼接着读。本地值只做离线/游客兜底，可能比服务端新
      // （刚读完但同步请求失败了），所以取两者较大者。
      final server = discussion.lastReadPostNumber;
      _serverReadFloor = server;
      _subscription = discussion.subscription;
      final local = prefs.getInt(_progressKey) ?? 0;
      final saved = local > server ? local : server;
      // 重新加载（如回复后刷新）时不能把已读位置改小。
      if (saved > _maxReadFloor) _maxReadFloor = saved;

      int? target;
      if ((widget.initialPostNumber ?? 0) > 0) {
        target = widget.initialPostNumber;
      } else if (!_didInitialRestore && saved > 1) {
        target = saved;
      } else if (anchor != null && anchor > 1) {
        target = anchor;
      }
      if (target != null && total > 0 && target > total) target = total;

      // 需要定位到中间楼层时用 page[near] 直接取目标附近的一页，
      // 既不要求从第一页顺序翻页，也能保证目标楼层马上可渲染。
      List<Post> raw;
      if (target != null && target > 1) {
        raw = await ForumService.instance
            .getPostsNear(widget.discussionId, target, limit: 40);
      } else {
        final page = await ForumService.instance
            .getPosts(widget.discussionId, offset: 0);
        raw = List<Post>.from(page.items);
      }
      if (!mounted) return;

      raw.sort((a, b) => (a.number ?? 0).compareTo(b.number ?? 0));
      final visible = raw.where((p) => !p.isHiddenPost).toList();
      final firstN = visible.isNotEmpty ? (visible.first.number ?? 1) : 1;
      final lastN =
          visible.isNotEmpty ? (visible.last.number ?? total) : total;

      if (firstLoad) {
        setState(() {
          _discussion = discussion;
          _title = discussion.title.isNotEmpty ? discussion.title : _title;
          // 过滤掉「已删除 / 未批准 / 空白残留」的楼层，避免显示已删除的评论。
          _posts
            ..clear()
            ..addAll(visible);
          _hasMoreBefore = firstN > 1;
          _hasMoreAfter = total > 0 ? lastN < total : raw.length >= 20;
          _loading = false;
        });
        _loadDone = true;
      } else {
        // 静默刷新：原地更新，不重建列表。
        //
        // 旧实现刷新时也会 clear() 后 addAll()，等于把整段楼层换掉：
        // ListView 里所有项都是新对象，正在显示的内容全部重建，配合
        // _hasMoreBefore 变化引起的 itemCount 平移，滚动位置就没了。
        // 这里按「楼层号」就地替换，列表项的 key 与顺序都不变，
        // 只有内容变了的楼层会重绘。
        final byNumber = <int, Post>{
          for (final p in visible)
            if (p.number != null) p.number!: p,
        };
        final beforePixels =
            _scroll.hasClients ? _scroll.position.pixels : 0.0;
        var changed = false;
        for (var i = 0; i < _posts.length; i++) {
          final n = _posts[i].number;
          final fresh = n == null ? null : byNumber[n];
          if (fresh != null && fresh.id != _posts[i].id) {
            _posts[i] = fresh;
            changed = true;
          }
        }
        if (changed ||
            _discussion?.lastPostNumber != discussion.lastPostNumber) {
          setState(() {
            _discussion = discussion;
            _title = discussion.title.isNotEmpty ? discussion.title : _title;
          });
        }
        // 刷新期间用户可能还在滑动，位置若被挤动就补回去。
        if (_scroll.hasClients) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || !_scroll.hasClients) return;
            final now = _scroll.position.pixels;
            if ((now - beforePixels).abs() > 1) {
              _expectingJump = true;
              _scroll.jumpTo(beforePixels.clamp(
                  0.0, _scroll.position.maxScrollExtent));
            }
          });
        }
      }
      _didInitialRestore = true;

      // 只有首次恢复阅读位置时才需要跳转；刷新时保持原地。
      if (firstLoad && target != null && target > 1) {
        await _jumpToFloor(widget.discussionId, target);
      }
      // 定位到此结束，之后才允许自动补前文。
      _initialPositioned = true;
      AppLogger.instance.i(
        'discussion_page',
        firstLoad ? '首次加载完成' : '后台刷新完成',
        detail: '楼层 $firstN-$lastN / 共 $total，'
            '已加载 ${_posts.length} 层，'
            'target=${target ?? "-"} '
            'hasMoreBefore=$_hasMoreBefore hasMoreAfter=$_hasMoreAfter',
      );
    } catch (e) {
      if (!mounted) return;
      AppLogger.instance.e(
        'discussion_page',
        '帖子加载失败',
        error: e,
      );
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  /// 向下加载更多楼层（以当前最后一楼为中心取下一页）。
  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMoreAfter || _posts.isEmpty) return;
    final last = _posts.last.number ?? 1;
    final total = _totalFloors;
    if (total > 0 && last >= total) {
      setState(() => _hasMoreAfter = false);
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final near = total > 0 ? (last + 20).clamp(1, total) : last + 20;
      final items = await ForumService.instance
          .getPostsNear(widget.discussionId, near, limit: 40);
      if (!mounted) return;
      final fresh = items
          .where((p) => (p.number ?? 0) > last && !p.isHiddenPost)
          .toList()
        ..sort((a, b) => (a.number ?? 0).compareTo(b.number ?? 0));
      final newLast = fresh.isNotEmpty ? (fresh.last.number ?? last) : last;
      AppLogger.instance.debug(
        'discussion_page',
        '加载更多：$last → $newLast（+${fresh.length} 层）',
        detail: 'total=$total hasMoreAfter=$_hasMoreAfter',
      );
      setState(() {
        _posts.addAll(fresh);
        _hasMoreAfter =
            fresh.isNotEmpty && (total > 0 ? newLast < total : true);
        _loadingMore = false;
      });
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_loadMore', e, s);
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  /// 向上加载更早的楼层（从中间楼层恢复阅读进度后补全前文）。
  Future<void> _loadEarlier() async {
    if (_loading || _loadingEarlier || !_hasMoreBefore || _posts.isEmpty) {
      return;
    }
    final first = _posts.first.number ?? 1;
    if (first <= 1) {
      if (mounted) setState(() => _hasMoreBefore = false);
      return;
    }
    setState(() => _loadingEarlier = true);
    try {
      final near = (first - 20).clamp(1, first - 1);
      final items = await ForumService.instance
          .getPostsNear(widget.discussionId, near, limit: 40);
      if (!mounted) return;
      final fresh = items
          .where((p) => (p.number ?? 0) < first && !p.isHiddenPost)
          .toList()
        ..sort((a, b) => (a.number ?? 0).compareTo(b.number ?? 0));
      final beforePixels = _scroll.hasClients ? _scroll.position.pixels : 0.0;
      // 记住「插入前第一层楼」在屏幕上的纵向位置。插入完成后用它的位移
      // 反向补偿，画面里的内容就不会动。
      final anchorNumber = _posts.isNotEmpty ? _posts.first.number : null;
      double? anchorBeforeY;
      if (anchorNumber != null) {
        final box = _keys[anchorNumber]?.currentContext?.findRenderObject();
        if (box is RenderBox && box.attached && box.hasSize) {
          anchorBeforeY = box.localToGlobal(Offset.zero).dy;
        }
      }
      final newFirst = fresh.isNotEmpty ? (fresh.first.number ?? first) : first;
      AppLogger.instance.i(
        'scroll',
        '加载更早：取到 ${fresh.length} 层（$newFirst-$first）',
        detail: 'posts=${_posts.length} hasMoreBefore=$_hasMoreBefore',
      );
      setState(() {
        _posts.insertAll(0, fresh);
        _hasMoreBefore = fresh.isNotEmpty && newFirst > 1;
        _loadingEarlier = false;
      });
      // 顶部插入内容后要把画面钉在原处。
      //
      // 不要再拿 maxScrollExtent 的差值当补偿量：整条列表的总高度是 sliver
      // 按已布局子项的平均高度外推出来的，插入 40 层后这个外推值会剧烈跳动
      // （实测 10624 → 80064 都出现过），差值毫无意义，补偿完就被甩到别的
      // 位置——用户看到的就是「点加载更早，人被抓到上面去」。
      //
      // 实测锚点最可靠：记录插入前第一层楼在屏幕上的 y，插入后同一层楼
      // 位移了多少，就把 pixels 反向修多少。锚点没布局出来时（离屏太远）
      // 不做补偿，宁可不动，也不要乱跳。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients || fresh.isEmpty) return;
        final position = _scroll.position;
        if (anchorBeforeY == null) {
          AppLogger.instance.i(
            'scroll',
            '前文插入：锚点未布局，跳过补偿（before=${beforePixels.toStringAsFixed(0)}）',
          );
          return;
        }
        final anchorNow = anchorNumber == null
            ? null
            : _keys[anchorNumber]?.currentContext?.findRenderObject();
        if (anchorNow is! RenderBox ||
            !anchorNow.attached ||
            !anchorNow.hasSize) {
          AppLogger.instance.i('scroll', '前文插入：锚点插入后消失，跳过补偿');
          return;
        }
        final delta = anchorNow.localToGlobal(Offset.zero).dy - anchorBeforeY;
        if (delta.abs() < 1) return;
        final target =
            (position.pixels + delta).clamp(0.0, position.maxScrollExtent);
        AppLogger.instance.i(
          'scroll',
          '前文插入补偿：锚点 #$anchorNumber 位移 ${delta.toStringAsFixed(0)}px '
          'pixels ${position.pixels.toStringAsFixed(0)} → '
          '${target.toStringAsFixed(0)}',
        );
        if ((target - position.pixels).abs() > 1) {
          _expectingJump = true;
          position.jumpTo(target);
        }
      });
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_loadEarlier', e, s);
      if (!mounted) return;
      // 自动补前文失败后要冷却，否则用户停在顶部时每帧都会重试，
      // 网络差的时候会打出一串失败请求。
      setState(() {
        _loadingEarlier = false;
        _earlierCooldownUntil =
            DateTime.now().add(const Duration(seconds: 8));
      });
    }
  }

  bool _hasFloor(int number) => _posts.any((p) => p.number == number);

  /// 楼层引用跳转。
  Future<void> _jumpToFloor(String discussionId, int number) async {
    if (discussionId != widget.discussionId) {
      // 跳转到其它帖子的楼层：打开新帖子并定位到该楼层。
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => DiscussionPage(
            discussionId: discussionId,
            initialPostNumber: number > 0 ? number : null,
          ),
        ),
      );
      return;
    }
    if (number <= 0) return;

    await _ensureFloorLoaded(number);
    if (!_hasFloor(number) || !mounted) return;

    setState(() => _highlightFloor = number);
    await _scrollToPost(number);

    // 2.5 秒后取消高亮。
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted && _highlightFloor == number) {
        setState(() => _highlightFloor = null);
      }
    });
  }

  /// 滚动定位到指定楼层。
  ///
  /// ListView 只会构建视口附近的项，目标楼层即使数据已加载也可能还没有
  /// 对应的 RenderObject。进入帖子恢复阅读位置时，目标楼层还没构建，这里
  /// 先按「目标楼层在已加载楼层里的位置 × 实测平均层高」一次性估算偏移并
  /// jumpTo 过去，把目标楼层拉进构建范围，再靠 ensureVisible 精确对齐。
  ///
  /// 平均层高取「当前已布局楼层的实测高度」，而不是 `maxScrollExtent /
  /// _posts.length`——后者会随着懒构建不断变大，估算值一路漂移，表现为
  /// 恢复阅读位置时页面反复跳闪、像被卡住。
  Future<void> _scrollToPost(int number, {bool instant = true}) async {
    await WidgetsBinding.instance.endOfFrame;
    // 估算式跳转只允许一次。
    //
    // 旧实现最多重试 24 次：每轮都按「index × 估算层高」重新 jumpTo，
    // 而跳转本身会把新楼层拉进构建范围、改变总高度，下一轮算出的目标又
    // 不一样——于是连续跳了十几次，用户看到的就是页面自己往下蹦。
    // 目标楼层一旦有了 RenderObject 就立刻 ensureVisible 收口，不再估算。
    var jumped = false;
    for (var attempt = 0; attempt < 24; attempt++) {
      if (!mounted) return;

      final ctx = _keys[number]?.currentContext;
      if (ctx != null) {
        await Scrollable.ensureVisible(
          ctx,
          duration: instant ? Duration.zero : const Duration(milliseconds: 300),
          curve: Curves.easeInOut,
          alignment: 0.05,
        );
        return;
      }

      if (!_scroll.hasClients) {
        await Future<void>.delayed(const Duration(milliseconds: 16));
        continue;
      }
      // 已经估算跳过一次就只等构建，不再重复估算：重复估算正是抖动的来源。
      if (jumped) {
        await WidgetsBinding.instance.endOfFrame;
        continue;
      }
      final pos = _scroll.position;

      final index = _posts.indexWhere((p) => p.number == number);
      double target;
      if (index >= 0) {
        // 头部（标题 + 板块 + 作者）约 150px，加上「加载更早」入口与
        // 目标楼层前面已经加载出来的楼层。
        final head = 150.0 + (_hasMoreBefore ? 48.0 : 0.0);
        target = head + index * _averagePostHeight();
      } else {
        // 数据里没有该楼层（正常不会发生）：退化为按方向翻一屏。
        target = pos.pixels + pos.viewportDimension * 0.85;
      }
      target = target.clamp(0.0, pos.maxScrollExtent);
      if ((target - pos.pixels).abs() > 1) {
        _expectingJump = true;
        _scroll.jumpTo(target);
        jumped = true;
      }
      await WidgetsBinding.instance.endOfFrame;
    }
  }

  /// 当前已布局楼层的实测平均高度，用于估算目标楼层的滚动偏移。
  /// 一条纯文本楼层的常见高度约 220，拿不到实测值时用它兜底。
  double _averagePostHeight() {
    double sum = 0;
    int count = 0;
    for (final n in _sortedFloors) {
      final ctx = _keys[n]?.currentContext;
      if (ctx == null) continue;
      final box = ctx.findRenderObject() as RenderBox?;
      if (box == null || !box.attached || !box.hasSize) continue;
      sum += box.size.height;
      count++;
    }
    return count > 0 ? (sum / count).clamp(60.0, 900.0) : 220.0;
  }

  /// 补载目标楼层（先向后、再向前），直到数据到位。
  Future<void> _ensureFloorLoaded(int number) async {
    if (_hasFloor(number)) return;

    // 目标离当前段很远（快速跳转 / 引用跳转）：直接以目标为中心重建
    // 楼层段，避免从上往下逐页请求几十次。
    final lastLoaded = _posts.isNotEmpty ? (_posts.last.number ?? 0) : 0;
    if (number > lastLoaded + 40) {
      try {
        final raw = await ForumService.instance
            .getPostsNear(widget.discussionId, number, limit: 40);
        if (!mounted) return;
        raw.sort((a, b) => (a.number ?? 0).compareTo(b.number ?? 0));
        final visible = raw.where((p) => !p.isHiddenPost).toList();
        if (visible.isEmpty) return;
        final total = _totalFloors;
        setState(() {
          _posts
            ..clear()
            ..addAll(visible);
          _hasMoreBefore = (visible.first.number ?? 1) > 1;
          _hasMoreAfter =
              total > 0 ? (visible.last.number ?? total) < total : true;
        });
        await WidgetsBinding.instance.endOfFrame;
        // 换了一整段楼层，旧的滚动偏移已经没有意义：它指向的是上一段
        // 内容里的某个位置，落到新段上就是随机位置（日志里 pixels 从
        // 8069 直接撞上 first=139 的新段）。这里回到顶部，由调用方
        // 随后用 _scrollToPost 精确对齐到目标楼层。
        if (mounted && _scroll.hasClients && _scroll.position.pixels > 0) {
          _expectingJump = true;
          _scroll.jumpTo(0);
          await WidgetsBinding.instance.endOfFrame;
        }
      } catch (e, s) {
        AppLogger.instance.swallow('discussion_page', '_ensureFloorLoaded', e, s);
        // 失败时回退到顺序加载。
      }
      if (_hasFloor(number)) return;
    }

    var guard = 0;
    while (!_hasFloor(number) && _hasMoreAfter && guard < 80) {
      await _loadMore();
      guard++;
    }
    guard = 0;
    while (!_hasFloor(number) && _hasMoreBefore && guard < 80) {
      await _loadEarlier();
      guard++;
    }
  }

  void _copyLink({int? postNumber}) {
    final base = AppConfig.baseUrl;
    final url = postNumber == null
        ? '$base/d/${widget.discussionId}'
        : '$base/d/${widget.discussionId}/$postNumber';
    Clipboard.setData(ClipboardData(text: url));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('链接已复制'), duration: Duration(seconds: 1)),
    );
  }

  /// 用外部浏览器打开当前帖子。
  Future<void> _openInBrowser() async {
    final uri = Uri.tryParse('${AppConfig.baseUrl}/d/${widget.discussionId}');
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e, s) {
      AppLogger.instance.swallow('discussion_page', '_openInBrowser', e, s);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('无法打开浏览器')),
        );
      }
    }
  }

  int get _totalFloors {
    final d = _discussion;
    if (d != null && d.lastPostNumber > 0) return d.lastPostNumber;
    if (_posts.isEmpty) return 0;
    return _posts.last.number ?? _posts.length;
  }

  Post? _postForFloor(int floor) {
    for (final p in _posts) {
      if (p.number == floor) return p;
    }
    return null;
  }

  String _yearMonth(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    return '${t.year}年${t.month}月';
  }

  Future<void> _jumpToEarliest() async {
    // 若当前处于中间的楼层段，先重建为从第一页开始。
    if (_posts.isNotEmpty && (_posts.first.number ?? 1) > 1) {
      try {
        final page = await ForumService.instance
            .getPosts(widget.discussionId, offset: 0);
        if (!mounted) return;
        final visible = page.items.where((p) => !p.isHiddenPost).toList();
        final total = _totalFloors;
        setState(() {
          _posts
            ..clear()
            ..addAll(visible);
          _hasMoreBefore = false;
          _hasMoreAfter = visible.isNotEmpty
              ? (visible.last.number ?? total) < total
              : false;
        });
        await WidgetsBinding.instance.endOfFrame;
      } catch (e, s) {
        AppLogger.instance.swallow('discussion_page', '_jumpToEarliest', e, s);
        // 失败时退化为滚到当前段顶部。
      }
    }
    if (!mounted) return;
    if (_scroll.hasClients) {
      await _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _jumpToLatest() async {
    // 补齐剩余楼层后再定位到底部。
    var guard = 0;
    while (_hasMoreAfter && !_loadingMore && guard < 100) {
      await _loadMore();
      guard++;
    }
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || !_scroll.hasClients) return;
    _scroll.animateTo(
      _scroll.position.maxScrollExtent,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOut,
    );
  }

  /// 快速跳转面板：最早内容 / 可拖动时间轴（x/y 条 + 日期）/ 最新回复。
  void _showQuickJump() {
    final total = _totalFloors;
    if (total <= 0) return;
    final initialFloor = _currentFloor > 0 ? _currentFloor.clamp(1, total) : 1;

    showModalBottomSheet<void>(
      context: context,
      builder: (_) => _QuickJumpSheet(
        total: total,
        initialFloor: initialFloor,
        yearMonthFor: (floor) => _yearMonth(_postForFloor(floor)?.createdAt),
        onJump: (floor) async {
          await _ensureFloorLoaded(floor);
          await _scrollToPost(floor, instant: true);
        },
        onEarliest: _jumpToEarliest,
        onLatest: _jumpToLatest,
      ),
    );
  }

  Future<void> _openUser(String username) async {
    // 优先解析为本地用户主页，失败则浏览器打开论坛主页。
    final user = await ForumService.instance.getUserByUsername(username);
    if (!mounted) return;
    if (user != null && user.id.isNotEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => UserPage(user: user)),
      );
      return;
    }
    final uri = Uri.tryParse('${AppConfig.baseUrl}/u/$username');
    if (uri != null) {
      try {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } catch (e, s) {
        AppLogger.instance.swallow('discussion_page', '_openUser', e, s);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('无法打开用户：$username')),
          );
        }
      }
    }
  }

  void _openReply({Post? quote}) {
    String? quoteContent;
    String? quoteAuthor;
    String? quotePostId;
    if (quote != null) {
      quoteContent = stripHtml(quote.contentHtml);
      // 帖子提及必须用「显示名」：`@"显示名"#p{id}`。用 username 时，昵称
      // 与用户名不一致的账号会被服务端解析成用户提及或纯文本，分类就错了。
      final author = quote.author;
      quoteAuthor = (author == null || author.displayName.isEmpty)
          ? author?.username
          : author.displayName;
      quotePostId = quote.id;
    }
    Navigator.of(context)
        .push(MaterialPageRoute(
          builder: (_) => ReplyPage(
            discussionId: widget.discussionId,
            discussionTitle: _title,
            quoteContent: quoteContent,
            quoteAuthor: quoteAuthor,
            postId: quotePostId,
          ),
        ))
        .then((_) => _load());
  }

  void _replacePost(Post updated) {
    final idx = _posts.indexWhere((p) => p.id == updated.id);
    if (idx >= 0 && mounted) {
      setState(() => _posts[idx] = updated);
    }
  }

  /// 打开某个楼层的编辑记录。
  void _openEditHistory(Post post) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditHistoryPage(
          postId: post.id,
          postNumber: post.number,
          authorName: post.author?.displayName,
        ),
      ),
    );
  }

  /// 编辑自己的回复：重新打开回复页并预填原文，成功后就地替换该楼层。
  Future<void> _openEdit(Post post) async {
    if (!_loggedIn) return _requireLogin();
    if (post.rawContent == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('没有取到原文，请到网页端编辑这条回复')),
      );
      return;
    }
    final updated = await Navigator.of(context).push<Post>(
      MaterialPageRoute<Post>(
        builder: (_) => ReplyPage(
          discussionId: widget.discussionId,
          discussionTitle: _title,
          editingPost: post,
        ),
      ),
    );
    if (!mounted || updated == null) return;
    final idx = _posts.indexWhere((p) => p.id == post.id);
    if (idx >= 0) setState(() => _posts[idx] = updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('修改已保存'), duration: Duration(seconds: 2)),
    );
  }

  /// 举报一条回复（flarum-flags）：选原因 + 可选补充说明。
  Future<void> _reportPost(Post post) async {
    if (!_loggedIn) return _requireLogin();
    final result = await showDialog<Map<String, String?>>(
      context: context,
      builder: (ctx) => FlagDialog(postNumber: post.number ?? 0),
    );
    if (result == null || !mounted) return;
    try {
      await ForumService.instance.flagPost(
        post.id,
        reason: result['reason'],
        reasonDetail: result['detail'],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已提交举报，感谢反馈')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('举报失败：$e')),
      );
    }
  }

  /// 设置该主题的关注方式：不关注 / 关注 / 忽略（核心 flarum-subscriptions）。
  Future<void> _setSubscription(String? value) async {
    if (!_loggedIn) return _requireLogin();
    if (_savingSubscription) return;
    setState(() => _savingSubscription = true);
    try {
      final updated = await ForumService.instance
          .setDiscussionSubscription(widget.discussionId, value);
      if (!mounted) return;
      // 只更新关注状态：PATCH 的返回体不含 tags/firstPost 等关系，
      // 整个替换会把页头的板块胶囊冲掉。
      setState(() => _subscription = updated.subscription);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('关注方式已更新：${_subscriptionLabel(_subscription)}'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('设置失败：$e')),
      );
    } finally {
      if (mounted) setState(() => _savingSubscription = false);
    }
  }

  String _subscriptionLabel(String? v) {
    if (v == 'follow') return '关注';
    if (v == 'ignore') return '忽略';
    return '不关注';
  }

  /// 顶栏的关注按钮：图标即当前状态，点开三选一。
  Widget _subscriptionAction(ColorScheme scheme) {
    final v = _subscription;
    final icon = v == 'follow'
        ? Icons.star
        : (v == 'ignore' ? Icons.visibility_off_outlined : Icons.star_border);
    return PopupMenuButton<String>(
      icon: Icon(icon),
      tooltip: '关注设置：${_subscriptionLabel(v)}',
      onSelected: (choice) =>
          _setSubscription(choice == 'none' ? null : choice),
      itemBuilder: (_) => [
        _subscriptionItem('none', Icons.star_border, '不关注', '仅在被提及时通知我', v),
        _subscriptionItem('follow', Icons.star, '关注', '有新回复时通知我', v),
        _subscriptionItem(
            'ignore', Icons.visibility_off_outlined, '忽略', '不再收到该主题的通知', v),
      ],
    );
  }

  PopupMenuItem<String> _subscriptionItem(
    String value,
    IconData icon,
    String label,
    String hint,
    String? current,
  ) {
    final selected = (value == 'none' ? null : value) == current;
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon,
              size: 19,
              color: selected ? Theme.of(context).colorScheme.primary : null),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label,
                    style: TextStyle(
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w500)),
                Text(hint,
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ],
            ),
          ),
          if (selected)
            Icon(Icons.check,
                size: 16, color: Theme.of(context).colorScheme.primary),
        ],
      ),
    );
  }

  /// 删除回复（软删除）。首帖删除会连带删除整个主题，需要额外确认。
  Future<void> _confirmDelete(Post post) async {
    if (!_loggedIn) return _requireLogin();
    if (_pendingDelete.contains(post.id)) return;
    final number = post.number ?? 0;
    final isFirst = number <= 1;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isFirst ? '删除主题？' : '删除这条回复？'),
        content: Text(
          isFirst
              ? '这是主题的首帖，删除后整个主题（含全部回复）都会消失，且无法在 App 内恢复。'
              : '删除后该回复将从帖子中移除。管理员仍可在后台恢复。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(
              primary: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _pendingDelete.add(post.id));
    try {
      await ForumService.instance.deletePost(post.id);
      if (!mounted) return;
      if (isFirst) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('主题已删除')),
        );
        Navigator.of(context).pop();
        return;
      }
      setState(() {
        _posts.removeWhere((p) => p.id == post.id);
        _keys.remove(number);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('回复已删除')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    } finally {
      if (mounted) setState(() => _pendingDelete.remove(post.id));
    }
  }

  bool get _loggedIn => context.read<AuthState>().isLoggedIn;

  /// 当前登录用户是否为该帖作者（自己的回复不显示表情按钮）。
  bool _isOwnPost(Post post) {
    final uid = context.read<AuthState>().userId;
    return uid != null && uid.isNotEmpty && post.author?.id == uid;
  }

  void _requireLogin() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('请先登录后再操作')),
    );
  }

  Future<void> _onVote(
    Post post, {
    required bool upvote,
    required bool downvote,
  }) async {
    if (_pendingVote.contains(post.id)) return;
    if (!_loggedIn) return _requireLogin();
    setState(() => _pendingVote.add(post.id));
    try {
      final updated = await ForumService.instance
          .vote(post.id, upvote: upvote, downvote: downvote);
      _replacePost(updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _pendingVote.remove(post.id));
    }
  }

  Future<void> _onReact(Post post, String? reactionId) async {
    if (_pendingReact.contains(post.id)) return;
    if (!_loggedIn) return _requireLogin();
    setState(() => _pendingReact.add(post.id));
    try {
      final updated = await ForumService.instance.react(post.id, reactionId);
      _replacePost(updated);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _pendingReact.remove(post.id));
    }
  }

  String? _reactionEmoji(String? id) {
    if (id == null) return null;
    for (final r in _reactions) {
      if (r.id == id) return r.emoji;
    }
    return null;
  }

  /// reaction id -> Emoji，供楼层底部的表情按钮展示所有人的回应。
  Map<String, String> get _reactionEmojiMap => {
        for (final r in _reactions) r.id: r.emoji,
      };

  /// 弹出表情选择面板（排除会转换为赞/踩的 thumbsup/thumbsdown）。
  void _showReactions(Post post) {
    final options = _reactions
        .where(
            (r) => r.identifier != 'thumbsup' && r.identifier != 'thumbsdown')
        .toList();
    final current = post.userReactionIdentifier;

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    const Text('选择表情',
                        style: TextStyle(fontWeight: FontWeight.bold)),
                    const Spacer(),
                    if (current != null)
                      TextButton(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _onReact(post, null);
                        },
                        child: const Text('取消回应'),
                      ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final r in options)
                        _reactionOption(sheetContext, post, r, current),
                      if (options.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text('暂无可用表情'),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        );
      },
    );
  }

  Widget _reactionOption(
    BuildContext sheetContext,
    Post post,
    Reaction reaction,
    String? current,
  ) {
    final selected = current == reaction.id;
    return InkWell(
      onTap: () {
        Navigator.pop(sheetContext);
        _onReact(post, selected ? null : reaction.id);
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? Theme.of(context).colorScheme.primary.withOpacity(0.12)
              : Colors.transparent,
          border: Border.all(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(reaction.emoji, style: const TextStyle(fontSize: 24)),
            const SizedBox(height: 4),
            Text(
              '${post.reactionCounts[reaction.id] ?? 0}',
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: AnimatedOpacity(
          opacity: _showAppBarTitle ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 180),
          child: Text(
            _title.isEmpty ? '帖子' : _title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        actions: [
          if (_loggedIn) _subscriptionAction(Theme.of(context).colorScheme),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert),
            tooltip: '更多',
            onSelected: (v) {
              if (v == 'copy') _copyLink();
              if (v == 'jump') _showQuickJump();
              if (v == 'browser') _openInBrowser();
            },
            itemBuilder: (ctx) => [
              PopupMenuItem(
                value: 'copy',
                child: Row(
                  children: const [
                    Icon(Icons.link, size: 20),
                    SizedBox(width: 10),
                    Text('复制链接'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'jump',
                child: Row(
                  children: const [
                    Icon(Icons.swap_vert, size: 20),
                    SizedBox(width: 10),
                    Text('快速跳转'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'browser',
                child: Row(
                  children: const [
                    Icon(Icons.open_in_browser, size: 20),
                    SizedBox(width: 10),
                    Text('从浏览器打开'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openReply(),
        icon: const Icon(Icons.reply),
        label: const Text('回复'),
      ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _posts.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('帖子加载失败'),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
          ],
        ),
      );
    }

    // 列表头部固定占两格：0 是正文标题，1 是「加载更早回复」。
    //
    // 关键点：第 1 格**永远存在**，没有更早楼层时也放一个 0 高度的占位。
    // 旧实现是 `1 + (_hasMoreBefore ? 1 : 0)`，一旦 _hasMoreBefore 从
    // true 变 false，后面所有楼层的索引整体 -1，ListView 按索引复用元素
    // 就会把「原来的第 n 项」当成「原来的第 n-1 项」——用户表现为向上滑
    // 一下、内容自己跳回后面几层。索引恒定，这个错位就不可能发生。
    const leadingCount = 2;
    return ListView.separated(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 88),
      // 预构建视口上下一屏半的楼层。
      //
      // ListView 默认 cacheExtent 只有 250px，没构建过的项高度全靠估算，
      // 滑过去时才用真实高度替换。楼层高度差异大（一张图、一段引用就能
      // 差几百像素），估算误差累积几层之后 maxScrollExtent 会突然重算，
      // 表现为「滑着滑着内容整体往上跳」。加大缓存范围能让实际高度提前
      // 就位，把重算幅度压到最小。
      cacheExtent: MediaQuery.of(context).size.height * 1.5,
      itemCount: leadingCount + _posts.length + (_hasMoreAfter ? 1 : 0),
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == 0) {
          return KeyedSubtree(
            key: const ValueKey('header'),
            child: _buildHeader(),
          );
        }
        if (i == 1) {
          // 有更早楼层时是入口按钮；没有时是 0 高度占位，索引保持不变。
          return _hasMoreBefore
              ? KeyedSubtree(
                  key: const ValueKey('earlier'),
                  child: _buildEarlierLoader(),
                )
              : const SizedBox.shrink(key: ValueKey('earlier-empty'));
        }
        final postIndex = i - leadingCount;
        if (postIndex >= _posts.length) {
          return const KeyedSubtree(
            key: ValueKey('more'),
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
          );
        }
        final post = _posts[postIndex];
        final number = post.number ?? (postIndex + 1);
        if (!_keys.containsKey(number)) {
          _keys[number] = GlobalKey();
        }
        return _KeepAlive(
          child: PostTile(
          key: _keys[number],
          post: post,
          isHighlighted: _highlightFloor == number,
          onImageTap: (urls, index) => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => ImageViewerPage(urls: urls, initialIndex: index),
            ),
          ),
          onFloorLink: _jumpToFloor,
          onUserLink: _openUser,
          onAuthorTap: post.author == null
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => UserPage(user: post.author!)),
                  ),
          onReply: () => _openReply(quote: post),
          onCopyLink: () => _copyLink(postNumber: number),
          onEditHistory:
              // 只编辑过一次的帖子不提供编辑记录：里面只有初始版本，
              // 打开也是空信息，反而多一层跳转。
              post.canViewEditHistory && post.revisionCount > 1
                  ? () => _openEditHistory(post)
                  : null,
          onEdit: post.canEdit == true ? () => _openEdit(post) : null,
          onDelete: post.canDelete == true ? () => _confirmDelete(post) : null,
          onReport: post.canFlag ? () => _reportPost(post) : null,
          onVote: (up, down) => _onVote(post, upvote: up, downvote: down),
          onReact: () => _showReactions(post),
          currentReactionEmoji: _reactionEmoji(post.userReactionIdentifier),
          reactionEmojis: _reactionEmojiMap,
          isOwnPost: _isOwnPost(post),
          ),
        );
      },
    );
  }

  /// 从中间楼层恢复阅读进度时，列表顶部的「加载更早回复」入口。
  Widget _buildEarlierLoader() {
    return InkWell(
      onTap: _loadingEarlier ? null : _loadEarlier,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Center(
          child: _loadingEarlier
              // 自动加载时这里是「正在补前文」，不再是一个需要点的按钮。
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '正在加载更早的回复',
                      style: TextStyle(
                        fontSize: 13,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.keyboard_double_arrow_up,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary),
                    const SizedBox(width: 6),
                    Text('加载更早的回复',
                        style: TextStyle(
                            fontSize: 13,
                            color: Theme.of(context).colorScheme.primary)),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final scheme = Theme.of(context).colorScheme;
    final d = _discussion;
    final tags = d?.tags ?? const <Tag>[];
    final firstPost = _posts.isNotEmpty && (_posts.first.number ?? 1) <= 1
        ? _posts.first
        : null;

    // 语义状态胶囊
    final badges = <Widget>[];
    if (d != null) {
      if (d.isStickiest || d.isSticky) {
        badges.add(const _DetailBadge(text: '置顶', color: AppTokens.sticky));
      } else if (d.isTagSticky) {
        badges.add(
            const _DetailBadge(text: '板块置顶', color: AppTokens.tagSticky));
      }
      if (d.hasBestAnswer) {
        badges.add(const _DetailBadge(text: '✓ 已解决', color: AppTokens.solved));
      }
      if (d.isLocked) {
        badges.add(const _DetailBadge(text: '已锁定', color: AppTokens.locked));
      }
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 板块标识与「置顶 / 已解决 / 已锁定」并排，整体在标题上方；
          // 详情页固定这样，不跟首页的显示位置设置走。
          if (badges.isNotEmpty || tags.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...badges,
                for (final t in tags.take(2))
                  TagChip(
                    tag: t,
                    compact: true,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TagDiscussionsPage(tag: t),
                      ),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          Text(
            _title,
            style: TextStyle(
                      fontSize: 22,
              fontWeight: FontWeight.w700,
              height: 1.35,
              letterSpacing: -0.4,
              color: scheme.onSurface,
            ),
          ),
          if (firstPost != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (firstPost.author != null)
                  UserAvatar(user: firstPost.author!, radius: 15),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              firstPost.author?.displayName ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          if (firstPost.author?.isAdmin ?? false) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppTokens.orange.withOpacity(0.14),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text('LV. ADMIN',
                                  style: TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w700,
                                      color: AppTokens.orange)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatDateTime(firstPost.createdAt),
                        style: TextStyle(
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant.withOpacity(0.75)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// 详情页语义状态胶囊。
class _DetailBadge extends StatelessWidget {
  const _DetailBadge({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: AppTokens.soft(color, 0.16),
        borderRadius: BorderRadius.circular(AppTokens.radiusPill),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          color: color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// 快速跳转面板（独立 StatefulWidget，保证拖动时滑块跟手、滚动不打架）。
class _QuickJumpSheet extends StatefulWidget {
  const _QuickJumpSheet({
    required this.total,
    required this.initialFloor,
    required this.yearMonthFor,
    required this.onJump,
    required this.onEarliest,
    required this.onLatest,
  });

  final int total;
  final int initialFloor;
  final String Function(int floor) yearMonthFor;
  final void Function(int floor) onJump;
  final VoidCallback onEarliest;
  final VoidCallback onLatest;

  @override
  State<_QuickJumpSheet> createState() => _QuickJumpSheetState();
}

class _QuickJumpSheetState extends State<_QuickJumpSheet> {
  late int _floor;

  @override
  void initState() {
    super.initState();
    _floor = widget.initialFloor;
  }

  /// 拖动过程中只更新显示，不触发滚动（避免楼层多时频繁跳转卡顿）。
  void _onChanged(double v) {
    final floor = v.round().clamp(1, widget.total);
    if (floor != _floor) setState(() => _floor = floor);
  }

  /// 松手后才真正跳转。
  void _onChangeEnd(double v) {
    final floor = v.round().clamp(1, widget.total);
    setState(() => _floor = floor);
    widget.onJump(floor);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final month = widget.yearMonthFor(_floor);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _option(Icons.keyboard_double_arrow_up, '最早内容', widget.onEarliest),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  '$_floor',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  ' / ${widget.total} 条',
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
                const Spacer(),
                if (month.isNotEmpty)
                  Text(
                    month,
                    style: const TextStyle(fontSize: 13, color: Colors.grey),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            if (widget.total > 1)
              SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 4,
                  thumbShape:
                      const RoundSliderThumbShape(enabledThumbRadius: 10),
                  overlayShape:
                      const RoundSliderOverlayShape(overlayRadius: 20),
                ),
                child: Slider(
                  value: _floor.toDouble().clamp(1, widget.total.toDouble()),
                  min: 1,
                  max: widget.total.toDouble(),
                  // 楼层较少时给予精确刻度；较多时用连续滑块，拖动更顺滑。
                  divisions: widget.total <= 200 ? widget.total - 1 : null,
                  activeColor: scheme.primary,
                  inactiveColor: scheme.onSurface.withOpacity(0.15),
                  onChanged: _onChanged,
                  onChangeEnd: _onChangeEnd,
                ),
              )
            else
              const SizedBox(height: 8),
            const SizedBox(height: 2),
            _option(Icons.keyboard_double_arrow_down, '最新回复', widget.onLatest),
            const SizedBox(height: 4),
            Text(
              '拖动滑块选择楼层，松手后跳转',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant.withOpacity(0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _option(IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: () {
        Navigator.pop(context);
        onTap();
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        child: Row(
          children: [
            Icon(icon, size: 22),
            const SizedBox(width: 10),
            Text(label, style: const TextStyle(fontSize: 15)),
          ],
        ),
      ),
    );
  }
}

/// 单个楼层。
class PostTile extends StatelessWidget {
  const PostTile({
    Key? key,
    required this.post,
    required this.isHighlighted,
    required this.onImageTap,
    required this.onFloorLink,
    required this.onUserLink,
    required this.onAuthorTap,
    required this.onReply,
    required this.onCopyLink,
    required this.onVote,
    required this.onReact,
    this.onEdit,
    this.onEditHistory,
    this.onDelete,
    this.onReport,
    this.currentReactionEmoji,
    this.reactionEmojis = const {},
    this.isOwnPost = false,
  }) : super(key: key);

  final Post post;
  final bool isHighlighted;
  final void Function(List<String>, int) onImageTap;
  final void Function(String, int) onFloorLink;
  final void Function(String) onUserLink;
  final VoidCallback? onAuthorTap;
  final VoidCallback onReply;
  final VoidCallback onCopyLink;
  final void Function(bool upvote, bool downvote) onVote;
  final VoidCallback onReact;

  /// 编辑该回复（无权限时为 null）。
  final VoidCallback? onEdit;

  /// 查看编辑记录（无权限或编辑次数不足时为 null）。
  final VoidCallback? onEditHistory;

  /// 删除该回复（无权限时为 null）。
  final VoidCallback? onDelete;

  /// 举报该回复（无权限时为 null）。
  final VoidCallback? onReport;

  /// 当前用户所选表情的 Emoji（用于在按钮上显示）。
  final String? currentReactionEmoji;

  /// reaction id -> Emoji 映射，用于展示该楼层收到的全部表情。
  final Map<String, String> reactionEmojis;

  /// 是否为当前登录用户自己的楼层（自己的回复不显示表情按钮）。
  final bool isOwnPost;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final number = post.number ?? 0;

    return Container(
      color: isHighlighted ? scheme.primary.withOpacity(0.10) : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: post.isEvent
          ? _buildEventTile(context, scheme, number)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (post.author != null) ...[
                      InkWell(
                        onTap: onAuthorTap,
                        borderRadius: BorderRadius.circular(999),
                        child: UserAvatar(user: post.author!, radius: 15),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          InkWell(
                            onTap: onAuthorTap,
                            child: Text(
                              post.author?.displayName ?? '未知用户',
                              // 与楼主的作者块统一：头像 15、昵称 13.5、时间 11.5。
                              style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                formatDateTime(post.createdAt),
                                style: TextStyle(
                                    fontSize: 11.5,
                                    color: scheme.onSurfaceVariant),
                              ),
                              if (post.editedAt != null) ...[
                                const Text(' · ',
                                    style: TextStyle(
                                        fontSize: 11.5, color: Colors.grey)),
                                if (onEditHistory != null)
                                  InkWell(
                                    onTap: onEditHistory,
                                    borderRadius: BorderRadius.circular(4),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 1, vertical: 2),
                                      child: Text(
                                        post.revisionCount > 1
                                            ? '已编辑 ${post.revisionCount} 次'
                                            : '已编辑',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.primary,
                                          decoration:
                                              TextDecoration.underline,
                                          decorationColor:
                                              scheme.primary.withOpacity(0.5),
                                        ),
                                      ),
                                    ),
                                  )
                                else
                                  const Text('已编辑',
                                      style: TextStyle(
                                          fontSize: 11.5, color: Colors.grey)),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '#$number',
                      style: TextStyle(
                          fontSize: 13, color: scheme.onSurfaceVariant),
                    ),
                    if (onEdit != null ||
                        onEditHistory != null ||
                        onDelete != null ||
                        onReport != null)
                      _floorMenu(scheme),
                  ],
                ),
                if (post.warnings.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _WarningBanner(warnings: post.warnings),
                ],
                const SizedBox(height: 12),
                HtmlContent(
                  html: post.contentHtml,
                  onImageTap: onImageTap,
                  onFloorLink: onFloorLink,
                  onUserLink: onUserLink,
                  // 正文里的 `[#板块]` 胶囊点开就是该板块的帖子列表。
                  onTagTap: (slug, name, color) {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TagDiscussionsPage(
                          tag: Tag.fromJson(<String, dynamic>{
                            'id': '',
                            'attributes': <String, dynamic>{
                              'name': name,
                              'slug': slug,
                              'color': color,
                            },
                          }),
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 2,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _voteButton(context, up: true),
                    _voteButton(context, up: false),
                    // 自己的回复不显示表情按钮（不能给自己加表情）。
                    if (!isOwnPost) _reactButton(context),
                    TextButton.icon(
                      onPressed: onReply,
                      icon: const Icon(Icons.reply, size: 16),
                      label: const Text('回复'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: onCopyLink,
                      icon: const Icon(Icons.link, size: 16),
                      label: const Text('复制'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  /// 系统事件帖子（改标签 / 置顶 / 锁定 / 改标题等）的可读卡片。
  Widget _buildEventTile(BuildContext context, ColorScheme scheme, int number) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: scheme.primary.withOpacity(0.12),
          ),
          child: Icon(_eventIcon(), size: 18, color: scheme.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                post.eventDescription,
                style: const TextStyle(fontSize: 14, height: 1.4),
              ),
              const SizedBox(height: 2),
              Text(
                formatDateTime(post.createdAt),
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              ),
            ],
          ),
        ),
        Text(
          '#$number',
          style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  IconData _eventIcon() {
    switch (post.contentType) {
      case 'discussionTagged':
        return Icons.label_outline;
      case 'discussionStickied':
      case 'discussionSuperStickied':
        return Icons.push_pin_outlined;
      case 'discussionRenamed':
        return Icons.edit_outlined;
      case 'discussionLocked':
        return Icons.lock_outline;
      default:
        return Icons.info_outline;
    }
  }

  /// 楼层右上角的「更多」菜单：编辑 / 编辑记录 / 举报 / 删除。
  Widget _floorMenu(ColorScheme scheme) {
    return PopupMenuButton<String>(
      icon: Icon(Icons.more_horiz, size: 18, color: scheme.onSurfaceVariant),
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
      tooltip: '楼层操作',
      onSelected: (v) {
        if (v == 'edit') onEdit?.call();
        if (v == 'history') onEditHistory?.call();
        if (v == 'delete') onDelete?.call();
        if (v == 'report') onReport?.call();
      },
      itemBuilder: (_) => [
        if (onEdit != null)
          PopupMenuItem<String>(
            value: 'edit',
            child: Row(
              children: const [
                Icon(Icons.edit_outlined, size: 19),
                SizedBox(width: 10),
                Text('编辑'),
              ],
            ),
          ),
        if (onEditHistory != null)
          PopupMenuItem<String>(
            value: 'history',
            child: Row(
              children: const [
                Icon(Icons.history, size: 19),
                SizedBox(width: 10),
                Text('编辑记录'),
              ],
            ),
          ),
        if (onReport != null)
          PopupMenuItem<String>(
            value: 'report',
            child: Row(
              children: const [
                Icon(Icons.flag_outlined, size: 19),
                SizedBox(width: 10),
                Text('举报'),
              ],
            ),
          ),
        if (onDelete != null)
          PopupMenuItem<String>(
            value: 'delete',
            child: Row(
              children: [
                Icon(Icons.delete_outline, size: 19, color: scheme.error),
                const SizedBox(width: 10),
                Text('删除回复', style: TextStyle(color: scheme.error)),
              ],
            ),
          ),
      ],
    );
  }

  Widget _voteButton(BuildContext context, {required bool up}) {
    final scheme = Theme.of(context).colorScheme;
    final selected = up ? post.hasUpvoted : post.hasDownvoted;
    final color = up ? scheme.primary : Colors.redAccent;
    final icon = up
        ? (selected ? Icons.thumb_up_alt : Icons.thumb_up_alt_outlined)
        : (selected ? Icons.thumb_down_alt : Icons.thumb_down_alt_outlined);
    final label = up ? (post.votes > 0 ? '${post.votes}' : '赞') : '踩';
    return TextButton.icon(
      onPressed: post.canVote
          ? () => up
              ? onVote(!post.hasUpvoted, false)
              : onVote(false, !post.hasDownvoted)
          : null,
      icon: Icon(icon, size: 16, color: selected ? color : null),
      label: Text(label),
      style: TextButton.styleFrom(
        primary: selected ? color : scheme.onSurfaceVariant,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }

  Widget _reactButton(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // 汇总该楼层收到的全部表情（含他人），按数量从多到少展示。
    final entries = post.reactionCounts.entries
        .where((e) => e.value > 0)
        .toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final hasAny = entries.isNotEmpty;

    // 自己的楼层且没有任何表情时不显示按钮（不能给自己加表情）。
    if (isOwnPost && !hasAny) return const SizedBox.shrink();

    final ownReacted = post.userReactionIdentifier != null;
    final preview = entries.take(3).map((e) {
      final emoji = reactionEmojis[e.key] ?? '😀';
      return e.value > 1 ? '$emoji ${e.value}' : emoji;
    }).join('  ');

    return TextButton.icon(
      // 自己的楼层只读展示别人给的表情，不能继续添加。
      onPressed: (isOwnPost || !post.canReact) ? null : onReact,
      icon: Icon(
        ownReacted ? Icons.emoji_emotions : Icons.emoji_emotions_outlined,
        size: 16,
        color: (ownReacted || hasAny) ? scheme.primary : null,
      ),
      label: Text(hasAny ? preview : '表情'),
      style: TextButton.styleFrom(
        primary: (ownReacted || hasAny) ? scheme.primary : scheme.onSurfaceVariant,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
    );
  }
}

/// 楼层上的站务警告条（askvortsov/flarum-moderator-warnings）。
///
/// 数据来自 `posts.warnings`，服务端只对作者本人或有
/// `user.viewWarnings` 权限的登录用户返回，因此未登录时不会出现。
class _WarningBanner extends StatelessWidget {
  const _WarningBanner({Key? key, required this.warnings}) : super(key: key);

  final List<WarningItem> warnings;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final totalStrikes =
        warnings.fold<int>(0, (sum, w) => sum + w.strikes);
    final shown = warnings.take(2).toList();
    final rest = warnings.length - shown.length;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withOpacity(0.36),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.gpp_maybe_outlined, size: 17, color: scheme.error),
              const SizedBox(width: 6),
              Text(
                '站务警告',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.error,
                ),
              ),
              // 记分是累计概念：0 分（口头提醒 / 未扣分）同样有信息量，
              // 所以不做隐藏，始终显示，避免用户以为没有记录。
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: (totalStrikes > 0
                          ? scheme.error
                          : scheme.onSurfaceVariant)
                      .withOpacity(0.14),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  '记 $totalStrikes 分',
                  style: TextStyle(
                    fontSize: 10,
                    color: totalStrikes > 0
                        ? scheme.error
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          for (final w in shown) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (w.addedByUser != null)
                  UserAvatar(user: w.addedByUser!, radius: 9),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '${w.addedByUser?.displayName ?? '管理员'} · ${formatDateTime(w.createdAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            if (w.publicComment.trim().isNotEmpty) ...[
              const SizedBox(height: 3),
              HtmlContent(html: w.publicComment, baseFontSize: 12.5),
            ],
          ],
          if (rest > 0) ...[
            const SizedBox(height: 6),
            Text(
              '另有 $rest 条警告',
              style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// 举报对话框（flarum-flags 的四档原因）。
///
/// 返回 `{'reason': ..., 'detail': ...}`；`reason` 为 null 表示「其他」，
/// 此时 detail 必填。
class FlagDialog extends StatefulWidget {
  const FlagDialog({Key? key, required this.postNumber}) : super(key: key);

  final int postNumber;

  @override
  State<FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<FlagDialog> {
  static const _reasons = <List<String>>[
    ['spam', '垃圾信息', '广告、刷屏、无意义的重复内容'],
    ['inappropriate', '不当内容', '辱骂、攻击或令人不适的内容'],
    ['off_topic', '偏离主题', '与当前主题无关的讨论'],
    ['other', '其他', '其他需要版主处理的情况'],
  ];

  String _reason = 'spam';
  final TextEditingController _detailCtrl = TextEditingController();

  @override
  void dispose() {
    _detailCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isOther = _reason == 'other';
    final canSubmit = !isOther || _detailCtrl.text.trim().isNotEmpty;
    return AlertDialog(
      title: Text('举报 #${widget.postNumber} 楼'),
      contentPadding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final r in _reasons)
              RadioListTile<String>(
                value: r[0],
                groupValue: _reason,
                dense: true,
                onChanged: (v) => setState(() => _reason = v ?? 'spam'),
                // 选中项的标题默认会继承 ListTile 的 selectedColor（主色），
                // 看上去跟「提交举报」按钮一个颜色；这里显式压回正文色，
                // 选中与否只靠圆点和字重区分。
                title: Text(
                  r[1],
                  style: TextStyle(
                    fontSize: 14,
                    color: scheme.onSurface,
                    fontWeight: _reason == r[0]
                        ? FontWeight.w600
                        : FontWeight.w400,
                  ),
                ),
                subtitle: Text(r[2],
                    style: TextStyle(
                        fontSize: 11, color: scheme.onSurfaceVariant)),
              ),
            if (isOther)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                child: TextField(
                  controller: _detailCtrl,
                  maxLines: 3,
                  maxLength: 200,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    hintText: '请说明举报原因',
                    border: InputBorder.none,
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          style: TextButton.styleFrom(primary: scheme.onSurfaceVariant),
          child: const Text('取消'),
        ),
        ElevatedButton(
          onPressed: canSubmit
              ? () => Navigator.of(context).pop({
                    'reason': isOther ? null : _reason,
                    'detail': _detailCtrl.text.trim(),
                  })
              : null,
          // M3 的 ElevatedButton 默认前景色就是 primary（它本来是「浅底 +
          // 主色字」），只换背景成 primary 会让文字和背景同色、整颗按钮糊成
          // 一片。这里显式把前景绑到 onPrimary。
          style: ElevatedButton.styleFrom(
            primary: scheme.primary,
            onPrimary: scheme.onPrimary,
          ),
          child: const Text('提交举报'),
        ),
      ],
    );
  }
}

/// 让列表项在滚出缓存区后仍保留已布局的高度。
///
/// ListView 对「没构建过」的项按平均值估算高度，对构建过的项用实测高度。
/// 楼层高矮差别很大（纯文字两百多，带图带引用的能到七八百），一旦某项
/// 被回收，它的实测高度就丢了、退回估算值——总高度于是在 21000 和 8600
/// 之间反复重算（手机上实测日志就是这样），画面表现为「滑着滑着内容整体
/// 跳动 / 像被复位」。
///
/// AutomaticKeepAlive 让 viewport 为这些项保留 element，实测高度不再丢，
/// 总高度稳定，位置也就稳定了。
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});

  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
