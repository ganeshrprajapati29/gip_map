import 'package:flutter/material.dart';

class PlayPauseButton extends StatelessWidget {
  final bool isPlaying;
  final VoidCallback onPlay;
  final VoidCallback onPause;

  const PlayPauseButton({
    super.key,
    required this.isPlaying,
    required this.onPlay,
    required this.onPause,
  });

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      backgroundColor: isPlaying ? Colors.red : Colors.green,
      onPressed: isPlaying ? onPause : onPlay,
      icon: Icon(isPlaying ? Icons.pause : Icons.play_arrow, size: 28),
      label: Text(isPlaying ? "Pause" : "Start"),
    );
  }
}
