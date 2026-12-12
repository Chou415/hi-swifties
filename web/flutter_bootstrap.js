{{flutter_js}}
{{flutter_build_config}}

// 入口 JS 带上版本号：绕过任何中间层/残留缓存，保证永远是这一版
(function () {
  try {
    var bc = window._flutter && _flutter.buildConfig;
    if (bc && bc.builds) {
      bc.builds.forEach(function (b) {
        if (b.mainJsPath === 'main.dart.js') b.mainJsPath = 'main.dart.js?v=2939';
      });
    }
  } catch (e) {}
})();

// CanvasKit 走本站，不走 gstatic：gstatic 在国内经常连不上，iOS 上就是一直白屏。
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "/canvaskit/",
    // 缺字回退字体也走本站代理（服务端抓一次落盘），国内不再卡在 gstatic
    fontFallbackBaseUrl: "/fonts/gstatic/",
  },
});
