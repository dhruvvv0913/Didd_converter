{{flutter_js}}
{{flutter_build_config}}

// No service worker: it would keep serving an old copy of the game after the server is
// updated, and an old app may not understand a newer server. The server sends
// "Cache-Control: no-cache" instead, so unchanged files still load from the browser cache.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then((all) => all.forEach((r) => r.unregister()));
}

// Load the rendering engine from this server, not Google's CDN, so the game also starts on a
// local network with no internet connection.
_flutter.loader.load({config: {canvasKitBaseUrl: 'canvaskit/'}});
