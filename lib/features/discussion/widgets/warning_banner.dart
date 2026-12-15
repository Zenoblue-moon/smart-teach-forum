// 楼层上的站务警告条。
part of '../discussion_page.dart';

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
