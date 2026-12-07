{{flutter_js}}
{{flutter_build_config}}

// CanvasKit 走本站，不走 gstatic：gstatic 在国内经常连不上，iOS 上就是一直白屏。
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "/canvaskit/",
    // 缺字回退字体也走本站代理（服务端抓一次落盘），国内不再卡在 gstatic
    fontFallbackBaseUrl: "/fonts/gstatic/",
  },
});
