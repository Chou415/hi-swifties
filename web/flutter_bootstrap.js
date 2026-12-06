{{flutter_js}}
{{flutter_build_config}}

// 关掉 Flutter 自带的“自杀式” Service Worker（它一装上就立刻注销自己，
// 等于完全不缓存），改由 web/sw.js 自己缓存引擎与字体，二次打开直接从磁盘取。
_flutter.loader.load();
