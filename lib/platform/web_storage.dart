import 'dart:js_interop';

@JS('localStorage.getItem')
external JSString? _get(JSString key);
@JS('localStorage.setItem')
external void _set(JSString key, JSString value);
String? read() => _get('uniremote.preferences'.toJS)?.toDart;
void save(String value) => _set('uniremote.preferences'.toJS, value.toJS);
