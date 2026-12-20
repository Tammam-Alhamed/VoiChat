import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';

class PostVideoDialog extends StatefulWidget {
  const PostVideoDialog({super.key, required this.url});

  final Uri url;

  @override
  State<PostVideoDialog> createState() => _PostVideoDialogState();
}

class _PostVideoDialogState extends State<PostVideoDialog> {
  late final VideoPlayerController _controller;
  late final Future<void> _initialization;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(widget.url);
    _initialization = _initialize();
  }

  Future<void> _initialize() async {
    await _controller.initialize();
    if (mounted) await _controller.play();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.black,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 560,
        height: MediaQuery.sizeOf(context).height * 0.65,
        child: Column(
          children: [
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, color: Colors.white),
              ),
            ),
            Expanded(
              child: FutureBuilder<void>(
                future: _initialization,
                builder: (context, snapshot) {
                  if (snapshot.hasError) return _playbackError();
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _buildPlayer();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: _controller,
      child: Center(
        child: AspectRatio(
          aspectRatio: _controller.value.aspectRatio,
          child: VideoPlayer(_controller),
        ),
      ),
      builder: (context, value, video) {
        if (value.hasError) return _playbackError();
        return Column(
          children: [
            Expanded(child: video!),
            VideoProgressIndicator(_controller, allowScrubbing: true),
            IconButton(
              icon: Icon(
                value.isPlaying ? Icons.pause : Icons.play_arrow,
                color: Colors.white,
                semanticLabel:
                    (value.isPlaying ? 'pause_video' : 'play_video').tr,
              ),
              onPressed: () async {
                if (value.isPlaying) {
                  await _controller.pause();
                } else {
                  await _controller.play();
                }
              },
            ),
          ],
        );
      },
    );
  }

  Widget _playbackError() => Center(
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text(
        'something_went_wrong'.tr,
        textAlign: TextAlign.center,
        style: Theme.of(
          context,
        ).textTheme.bodyMedium?.copyWith(color: Colors.white),
      ),
    ),
  );
}
