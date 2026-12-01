import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Phát video từ URL, chạm để phát / dừng.
class VideoPlayerView extends StatefulWidget {
  const VideoPlayerView({super.key, required this.url, this.headers = const {}, this.loop = true});
  final String url;
  final Map<String, String> headers; // vd. token khi video cần đăng nhập
  final bool loop;

  @override
  State<VideoPlayerView> createState() => _VideoPlayerViewState();
}

class _VideoPlayerViewState extends State<VideoPlayerView> {
  late final VideoPlayerController _c = VideoPlayerController.networkUrl(
    Uri.parse(widget.url),
    httpHeaders: widget.headers,
  );
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _c
        .initialize()
        .then((_) {
          _c.setLooping(widget.loop);
          if (mounted) setState(() {});
        })
        .catchError((_) {
          if (mounted) setState(() => _error = true);
        });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return const SizedBox(height: 200, child: Center(child: Text('Không tải được video')));
    }
    if (!_c.value.isInitialized) {
      return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
    }
    return AspectRatio(
      aspectRatio: _c.value.aspectRatio,
      child: GestureDetector(
        onTap: () => setState(() => _c.value.isPlaying ? _c.pause() : _c.play()),
        child: Stack(
          alignment: Alignment.center,
          children: [
            VideoPlayer(_c),
            if (!_c.value.isPlaying)
              const CircleAvatar(
                radius: 28,
                backgroundColor: Colors.black45,
                child: Icon(Icons.play_arrow, color: Colors.white, size: 36),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: VideoProgressIndicator(_c, allowScrubbing: true),
            ),
          ],
        ),
      ),
    );
  }
}
