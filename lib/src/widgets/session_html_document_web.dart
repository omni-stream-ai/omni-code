import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Widget sessionHtmlDocument(
  String data, {
  required double initialOffset,
  required void Function(double Function()) onScrollReader,
}) =>
    HtmlElementView.fromTagName(
      tagName: 'iframe',
      onElementCreated: (element) {
        final frame = element as web.HTMLIFrameElement;
        // Allow measuring the document without letting its scripts run or
        // sending the application's origin along with external resources.
        frame
          ..setAttribute('sandbox', 'allow-same-origin')
          ..setAttribute('title', 'HTML preview')
          ..referrerPolicy = 'no-referrer'
          ..style.border = '0';
        onScrollReader(() {
          try {
            return frame.contentWindow?.scrollY ?? 0;
          } catch (_) {
            return 0;
          }
        });
        if (initialOffset > 0) {
          frame.addEventListener(
              'load',
              ((web.Event _) {
                frame.contentWindow?.scrollTo(0.toJS, initialOffset);
              }).toJS,
              web.AddEventListenerOptions(once: true));
        }
        final source = data.replaceFirst(
            RegExp(r'^\s*<!doctype[^>]*>', caseSensitive: false), '');
        frame
            .srcdoc = ('<!doctype html><meta http-equiv="Content-Security-Policy" '
                'content="default-src \'none\'; style-src \'unsafe-inline\'; img-src data:; font-src data:">'
                '$source')
            .toJS;
      },
    );
