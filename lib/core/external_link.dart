import 'package:flutter/services.dart';

const _links = MethodChannel('crew/links');

/// Opens [url] in the phone's browser or PDF viewer (the web's
/// `openExternalUrl`), where the document can be printed or shared.
/// Returns why it couldn't, or null when it opened.
Future<String?> openExternalUrl(String url) async {
  final link = url.trim();
  if (link.isEmpty) return 'The document link is not available yet.';
  try {
    final opened = await _links.invokeMethod<bool>('open', {'url': link});
    return opened == true ? null : 'No app on this phone can open the PDF.';
  } on MissingPluginException {
    return 'Opening documents is not supported on this device yet.';
  } on PlatformException catch (e) {
    return e.message ?? 'Could not open the document.';
  }
}
