{{flutter_js}}
{{flutter_build_config}}

// SmartBus is tested locally during development. Avoid registering the Flutter
// service worker here because stale cached bundles can keep showing a blank app
// after code changes.
_flutter.loader.load();
