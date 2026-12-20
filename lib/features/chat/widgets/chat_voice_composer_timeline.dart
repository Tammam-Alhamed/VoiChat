import 'package:flutter/material.dart';

class ChatVoiceComposerTimeline extends StatelessWidget {
  const ChatVoiceComposerTimeline({
    super.key,
    required this.duration,
    required this.waveform,
  });

  final Widget duration;
  final Widget waveform;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => Row(
        textDirection: TextDirection.ltr,
        children: [
          SizedBox(
            width: (constraints.maxWidth * 0.4).clamp(0.0, 52.0),
            height: 22,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: duration,
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6),
              child: SizedBox(height: 32, child: waveform),
            ),
          ),
        ],
      ),
    );
  }
}
