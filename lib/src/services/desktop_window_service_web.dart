// ignore: deprecated_member_use, avoid_web_libraries_in_flutter
import 'dart:html' as html;

Future<void> openDesktopWindow({Uri? location}) async {
  final root = Uri.base.resolve(html.document.baseUri ?? '/');
  final uri = location == null ? root : root.replace(query: location.query);
  html.window.open(uri.toString(), '_blank',
      location == null ? '' : 'popup,width=920,height=720,noopener');
}
