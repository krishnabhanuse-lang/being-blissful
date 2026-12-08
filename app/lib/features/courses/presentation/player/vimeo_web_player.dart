import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../../core/config/env.dart';
import '../../domain/course_models.dart';
import 'lesson_video_player.dart';
import 'vimeo_html.dart';

class VimeoWebPlayer extends StatefulWidget {
  const VimeoWebPlayer({super.key, required this.playback, required this.callbacks});
  final LessonPlayback playback;
  final PlayerCallbacks callbacks;

  @override
  State<VimeoWebPlayer> createState() => _VimeoWebPlayerState();
}

class _VimeoWebPlayerState extends State<VimeoWebPlayer> {
  late final WebViewController _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    final domain = Env.vimeoEmbedDomain;
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..addJavaScriptChannel('BB', onMessageReceived: _onMessage)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) => isAllowedPlayerNavigation(r.url, domain)
            ? NavigationDecision.navigate
            : NavigationDecision.prevent,
      ))
      // Loading with the whitelisted origin lets Vimeo's domain-level privacy accept the embed.
      ..loadHtmlString(
        buildVimeoPlayerHtml(
          videoId: widget.playback.vimeoVideoId,
          hash: widget.playback.vimeoHash,
          startAtSeconds: widget.playback.completed ? 0 : widget.playback.positionSeconds,
        ),
        baseUrl: 'https://$domain/',
      );
  }

  void _onMessage(JavaScriptMessage m) {
    final Map<String, dynamic> data;
    try {
      data = jsonDecode(m.message) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final seconds = (data['seconds'] as num?)?.round() ?? 0;
    final duration = (data['duration'] as num?)?.round() ?? 0;
    switch (data['event']) {
      case 'ready':
        if (mounted) setState(() => _ready = true);
      case 'time' || 'pause':
        widget.callbacks.onProgress(seconds, duration);
      case 'ended':
        widget.callbacks.onEnded(seconds);
      case 'error':
        widget.callbacks.onError((data['message'] as String?) ?? 'Video could not be played');
    }
  }

  @override
  void dispose() {
    _controller.runJavaScript('window.bbPause && window.bbPause()').catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(fit: StackFit.expand, children: [
      WebViewWidget(controller: _controller),
      if (!_ready) const Center(child: CircularProgressIndicator()),
    ]);
  }
}
