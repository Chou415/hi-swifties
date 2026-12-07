{{flutter_js}}
{{flutter_build_config}}

// CanvasKit 走本站，不走 gstatic：gstatic 在国内经常连不上，iOS 上就是一直白屏。
_flutter.loader.load({
  config: {
    canvasKitBaseUrl: "/canvaskit/",
  },
});
