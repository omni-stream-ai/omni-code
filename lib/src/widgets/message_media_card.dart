import 'package:flutter/material.dart';

import '../bridge_client.dart';

class MessageMediaCard extends StatefulWidget {
  const MessageMediaCard({
    super.key,
    required this.cardKey,
    required this.backgroundColor,
    required this.borderColor,
    required this.thumbnailBackgroundColor,
    required this.load,
    required this.buildThumbnail,
    required this.onOpen,
    this.errorThumbnail,
  });

  final Key cardKey;
  final Color backgroundColor, borderColor, thumbnailBackgroundColor;
  final Future<BridgeFileResponse>? Function() load;
  final Widget Function(
    BridgeFileResponse? file,
    Future<BridgeFileResponse>? fileFuture,
  ) buildThumbnail;
  final void Function(Future<BridgeFileResponse>? fileFuture) onOpen;
  final Widget? errorThumbnail;

  @override
  State<MessageMediaCard> createState() => _MessageMediaCardState();
}

class _MessageMediaCardState extends State<MessageMediaCard> {
  Future<BridgeFileResponse>? _fileFuture;

  @override
  void initState() {
    super.initState();
    _fileFuture = widget.load();
  }

  @override
  void didUpdateWidget(covariant MessageMediaCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cardKey != widget.cardKey) _fileFuture = widget.load();
  }

  Widget _card(Widget thumbnail) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: widget.cardKey,
        onTap: () => widget.onOpen(_fileFuture),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 60,
          height: 60,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: widget.backgroundColor,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: widget.borderColor),
          ),
          child: Container(
            decoration: BoxDecoration(
              color: widget.thumbnailBackgroundColor,
              borderRadius: BorderRadius.circular(4),
            ),
            clipBehavior: Clip.antiAlias,
            child: thumbnail,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fileFuture = _fileFuture;
    if (fileFuture == null) return _card(widget.buildThumbnail(null, null));
    return FutureBuilder<BridgeFileResponse>(
      future: fileFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _card(const Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ));
        }
        if (snapshot.hasError || !snapshot.hasData) {
          final error = widget.errorThumbnail;
          return error == null ? const SizedBox.shrink() : _card(error);
        }
        return _card(widget.buildThumbnail(snapshot.data, fileFuture));
      },
    );
  }
}
