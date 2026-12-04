{{flutter_js}}
{{flutter_build_config}}

// No service worker: it would keep serving an old copy of the game after the server is
// updated, and an old app may not understand a newer server. The server sends
// "Cache-Control: no-cache" instead, so unchanged files still load from the browser cache.
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.getRegistrations().then((all) => all.forEach((r) => r.unregister()));
}

_flutter.loader.load();
