package com.smartteach.smart_teach_client

import androidx.multidex.MultiDexApplication

/**
 * 启用 Multidex 支持：项目方法数超过 64K（minSdk 19 < 21 需显式 Application）。
 */
class MultiDexApp : MultiDexApplication()
