import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import '../../../core/theme.dart';
import '../../training/providers/training_provider.dart';
import '../../../core/app_language.dart';

// ─── Main screen ──────────────────────────────────────────────────────────────

class TrainingModulesScreen extends ConsumerStatefulWidget {
  const TrainingModulesScreen({super.key});

  @override
  ConsumerState<TrainingModulesScreen> createState() => _TrainingModulesScreenState();
}

class _TrainingModulesScreenState extends ConsumerState<TrainingModulesScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(trainingProvider.notifier).load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(trainingProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Training Modules'),
          style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18),
        ),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: _buildBody(state),
    );
  }

  Widget _buildBody(TrainingState state) {
    if (state.isLoading) {
      return Center(child: CircularProgressIndicator(color: context.jf.brand));
    }
    if (state.error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.wifi_off, size: 48, color: context.jf.textSecondary),
            const SizedBox(height: 12),
            Text(state.error!, style: TextStyle(color: context.jf.textSecondary)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => ref.read(trainingProvider.notifier).load(),
              style: ElevatedButton.styleFrom(backgroundColor: context.jf.brandFill, foregroundColor: Colors.white),
              child: Text(context.l10n.text('Retry')),
            ),
          ],
        ),
      );
    }
    if (state.videos.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.play_lesson_outlined, size: 64, color: context.jf.brand.withAlpha(80)),
            const SizedBox(height: 16),
            Text(context.l10n.text('No training videos yet'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: context.jf.textPrimary)),
            const SizedBox(height: 6),
            Text(context.l10n.text('Your training content will appear here\nonce it is uploaded by the team.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
            ),
          ],
        ),
      );
    }

    final byCategory = state.byCategory;
    final categories = byCategory.keys.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: categories.length,
      itemBuilder: (_, i) {
        final cat = categories[i];
        return _CategorySection(category: cat, videos: byCategory[cat]!);
      },
    );
  }
}

// ─── Category section ─────────────────────────────────────────────────────────

class _CategorySection extends StatelessWidget {
  final String category;
  final List<TrainingVideoModel> videos;
  const _CategorySection({required this.category, required this.videos});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: context.jf.brand.withAlpha(20),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.jf.brand.withAlpha(60)),
                ),
                child: Text(category,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.jf.brand)),
              ),
              const SizedBox(width: 8),
              Text(context.l10n.text('${videos.length} video${videos.length == 1 ? '' : 's'}'),
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
            ],
          ),
        ),
        ...videos.map((v) => _VideoCard(video: v)),
        const SizedBox(height: 12),
      ],
    );
  }
}

// ─── Video card ───────────────────────────────────────────────────────────────

class _VideoCard extends StatefulWidget {
  final TrainingVideoModel video;
  const _VideoCard({required this.video});

  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard> {
  VideoPlayerController? _ctrl;
  bool _expanded = false;
  bool _ready = false;

  Future<void> _openPlayer() async {
    setState(() => _expanded = true);
    if (_ctrl == null) {
      _ctrl = VideoPlayerController.networkUrl(Uri.parse(widget.video.videoUrl));
      _ctrl!.addListener(_onCtrlUpdate);
      _ctrl!.setLooping(false);
      await _ctrl!.initialize();
      if (!mounted) return;
      setState(() => _ready = true);
      _ctrl!.play();
    } else {
      _ctrl!.play();
      setState(() {});
    }
  }

  void _onCtrlUpdate() {
    if (mounted) setState(() {});
  }

  void _closePlayer() {
    _ctrl?.pause();
    setState(() => _expanded = false);
  }

  Future<void> _goFullScreen() async {
    if (_ctrl == null || !_ready) return;
    final wasPlaying = _ctrl!.value.isPlaying;
    _ctrl!.pause();
    await Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _FullScreenVideoPage(
          ctrl: _ctrl!,
          title: widget.video.title,
          autoPlay: wasPlaying,
        ),
      ),
    );
    // Restore state after returning
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ctrl?.removeListener(_onCtrlUpdate);
    _ctrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
        boxShadow: [BoxShadow(color: context.jf.hardShadow, blurRadius: 0, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Inline player ─────────────────────────────────────────────────
          if (_expanded)
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              child: _ready && _ctrl != null
                  ? _InlinePlayer(ctrl: _ctrl!, onClose: _closePlayer, onFullScreen: _goFullScreen)
                  : Container(
                      height: 210,
                      color: Colors.black,
                      child: Center(
                        child: CircularProgressIndicator(color: context.jf.brand, strokeWidth: 2),
                      ),
                    ),
            ),

          // ── Card row ──────────────────────────────────────────────────────
          InkWell(
            onTap: _expanded ? null : _openPlayer,
            borderRadius: BorderRadius.vertical(
              top: _expanded ? Radius.zero : const Radius.circular(14),
              bottom: const Radius.circular(14),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_expanded) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: widget.video.thumbnailUrl != null
                          ? CachedNetworkImage(
                              imageUrl: widget.video.thumbnailUrl!,
                              width: 72,
                              height: 54,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const _PlayPlaceholder(),
                            )
                          : const _PlayPlaceholder(),
                    ),
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.video.title,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: context.jf.textPrimary),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (widget.video.description != null && widget.video.description!.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            widget.video.description!,
                            style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.4),
                            maxLines: _expanded ? 4 : 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (widget.video.durationSeconds != null) ...[
                              Icon(Icons.access_time, size: 13, color: context.jf.textSecondary),
                              const SizedBox(width: 4),
                              Text(widget.video.formattedDuration,
                                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                              const SizedBox(width: 12),
                            ],
                            if (!_expanded)
                              _WatchChip(),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Inline player with controls ─────────────────────────────────────────────

class _InlinePlayer extends StatefulWidget {
  final VideoPlayerController ctrl;
  final VoidCallback onClose;
  final VoidCallback onFullScreen;
  const _InlinePlayer({required this.ctrl, required this.onClose, required this.onFullScreen});

  @override
  State<_InlinePlayer> createState() => _InlinePlayerState();
}

class _InlinePlayerState extends State<_InlinePlayer> {
  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    widget.ctrl.addListener(_onCtrl);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.ctrl.removeListener(_onCtrl);
    super.dispose();
  }

  void _onCtrl() {
    if (mounted) setState(() {});
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (widget.ctrl.value.isPlaying) {
      _hideTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  void _onTapVideo() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  void _togglePlay() {
    if (widget.ctrl.value.isPlaying) {
      widget.ctrl.pause();
      setState(() => _showControls = true);
      _hideTimer?.cancel();
    } else {
      widget.ctrl.play();
      _scheduleHide();
    }
  }

  void _seek(Duration delta) {
    final pos = widget.ctrl.value.position;
    final dur = widget.ctrl.value.duration;
    final next = pos + delta;
    widget.ctrl.seekTo(next < Duration.zero ? Duration.zero : (next > dur ? dur : next));
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final isPlaying = ctrl.value.isPlaying;
    final isBuffering = ctrl.value.isBuffering;
    final position = ctrl.value.position;
    final duration = ctrl.value.duration;
    final isMuted = ctrl.value.volume == 0;

    return AspectRatio(
      aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9,
      child: GestureDetector(
        onTap: _onTapVideo,
        child: ColoredBox(
          color: Colors.black,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Video
              VideoPlayer(ctrl),

              // Buffering spinner
              if (isBuffering)
                const CircularProgressIndicator(color: Colors.white54, strokeWidth: 2),

              // Controls overlay
              AnimatedOpacity(
                opacity: _showControls ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 220),
                child: IgnorePointer(
                  ignoring: !_showControls,
                  child: Stack(
                    children: [
                      // Gradient overlay
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withAlpha(140),
                              Colors.transparent,
                              Colors.transparent,
                              Colors.black.withAlpha(160),
                            ],
                            stops: const [0, 0.25, 0.65, 1],
                          ),
                        ),
                      ),

                      // Top row: close
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Row(
                          children: [
                            _CtrlBtn(icon: Icons.close, onTap: widget.onClose, size: 20),
                          ],
                        ),
                      ),

                      // Center row: rewind | play/pause | forward
                      Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _CtrlBtn(icon: Icons.replay_10, onTap: () => _seek(const Duration(seconds: -10)), size: 28),
                            const SizedBox(width: 20),
                            GestureDetector(
                              onTap: _togglePlay,
                              child: Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  color: Colors.white.withAlpha(25),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white60, width: 1.5),
                                ),
                                child: Icon(
                                  isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 34,
                                ),
                              ),
                            ),
                            const SizedBox(width: 20),
                            _CtrlBtn(icon: Icons.forward_10, onTap: () => _seek(const Duration(seconds: 10)), size: 28),
                          ],
                        ),
                      ),

                      // Bottom bar: time | slider | duration | mute | fullscreen
                      Positioned(
                        bottom: 0,
                        left: 0,
                        right: 0,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(10, 0, 10, 6),
                          child: Row(
                            children: [
                              Text(_fmt(position),
                                  style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600)),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderThemeData(
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                                    trackHeight: 2.5,
                                    activeTrackColor: context.jf.brand,
                                    inactiveTrackColor: Colors.white24,
                                    thumbColor: Colors.white,
                                    overlayColor: Colors.white24,
                                  ),
                                  child: Slider(
                                    value: duration.inMilliseconds > 0
                                        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
                                        : 0,
                                    onChanged: (v) {
                                      ctrl.seekTo(Duration(milliseconds: (v * duration.inMilliseconds).round()));
                                      _scheduleHide();
                                    },
                                  ),
                                ),
                              ),
                              Text(_fmt(duration),
                                  style: const TextStyle(color: Colors.white54, fontSize: 11)),
                              const SizedBox(width: 4),
                              _CtrlBtn(
                                icon: isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                onTap: () {
                                  ctrl.setVolume(isMuted ? 1.0 : 0.0);
                                  _scheduleHide();
                                },
                                size: 20,
                              ),
                              _CtrlBtn(icon: Icons.fullscreen_rounded, onTap: widget.onFullScreen, size: 22),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _fmt(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

// ─── Full-screen video page ───────────────────────────────────────────────────

class _FullScreenVideoPage extends StatefulWidget {
  final VideoPlayerController ctrl;
  final String title;
  final bool autoPlay;

  const _FullScreenVideoPage({
    required this.ctrl,
    required this.title,
    required this.autoPlay,
  });

  @override
  State<_FullScreenVideoPage> createState() => _FullScreenVideoPageState();
}

class _FullScreenVideoPageState extends State<_FullScreenVideoPage> {
  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    widget.ctrl.addListener(_onCtrl);
    if (widget.autoPlay) widget.ctrl.play();
    _scheduleHide();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    widget.ctrl.removeListener(_onCtrl);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  void _onCtrl() {
    if (mounted) setState(() {});
    // When video ends, show controls again
    if (!widget.ctrl.value.isPlaying && widget.ctrl.value.position >= widget.ctrl.value.duration) {
      _hideTimer?.cancel();
      if (mounted) setState(() => _showControls = true);
    }
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (widget.ctrl.value.isPlaying) {
      _hideTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  void _onTap() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _scheduleHide();
  }

  void _togglePlay() {
    if (widget.ctrl.value.isPlaying) {
      widget.ctrl.pause();
      setState(() => _showControls = true);
      _hideTimer?.cancel();
    } else {
      // If video ended, restart
      if (widget.ctrl.value.position >= widget.ctrl.value.duration) {
        widget.ctrl.seekTo(Duration.zero);
      }
      widget.ctrl.play();
      _scheduleHide();
    }
  }

  void _seek(Duration delta) {
    final pos = widget.ctrl.value.position;
    final dur = widget.ctrl.value.duration;
    final next = pos + delta;
    widget.ctrl.seekTo(next < Duration.zero ? Duration.zero : (next > dur ? dur : next));
    _scheduleHide();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = widget.ctrl;
    final isPlaying = ctrl.value.isPlaying;
    final isBuffering = ctrl.value.isBuffering;
    final position = ctrl.value.position;
    final duration = ctrl.value.duration;
    final isMuted = ctrl.value.volume == 0;
    final isEnded = !isPlaying && position >= duration && duration > Duration.zero;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _onTap,
        child: Stack(
          children: [
            // ── Video ───────────────────────────────────────────────────────
            Center(
              child: AspectRatio(
                aspectRatio: ctrl.value.aspectRatio > 0 ? ctrl.value.aspectRatio : 16 / 9,
                child: VideoPlayer(ctrl),
              ),
            ),

            // ── Buffering ───────────────────────────────────────────────────
            if (isBuffering)
              const Center(
                child: CircularProgressIndicator(color: Colors.white54, strokeWidth: 2),
              ),

            // ── Video ended overlay ─────────────────────────────────────────
            if (isEnded)
              Center(
                child: GestureDetector(
                  onTap: _togglePlay,
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white38, width: 1.5),
                    ),
                    child: const Icon(Icons.replay_rounded, color: Colors.white, size: 38),
                  ),
                ),
              ),

            // ── Controls overlay ─────────────────────────────────────────────
            AnimatedOpacity(
              opacity: _showControls ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 250),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withAlpha(180),
                        Colors.transparent,
                        Colors.transparent,
                        Colors.black.withAlpha(200),
                      ],
                      stops: const [0, 0.28, 0.62, 1],
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      children: [
                        // ── Top bar ───────────────────────────────────────────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: const _IconChip(icon: Icons.arrow_back_ios_new_rounded, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  context.l10n.text(widget.title),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    shadows: [Shadow(color: Colors.black54, blurRadius: 0)],
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),

                        // ── Center controls ───────────────────────────────────
                        Expanded(
                          child: Center(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _BigCtrlBtn(
                                  icon: Icons.replay_10_rounded,
                                  label: '10s',
                                  onTap: () => _seek(const Duration(seconds: -10)),
                                ),
                                const SizedBox(width: 32),
                                GestureDetector(
                                  onTap: _togglePlay,
                                  child: Container(
                                    width: 68,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withAlpha(28),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: Colors.white70, width: 2),
                                    ),
                                    child: Icon(
                                      isEnded
                                          ? Icons.replay_rounded
                                          : isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                      color: Colors.white,
                                      size: 42,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 32),
                                _BigCtrlBtn(
                                  icon: Icons.forward_10_rounded,
                                  label: '10s',
                                  onTap: () => _seek(const Duration(seconds: 10)),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // ── Bottom bar ────────────────────────────────────────
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                          child: Row(
                            children: [
                              Text(
                                _fmt(position),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderThemeData(
                                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                                    overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
                                    trackHeight: 3,
                                    activeTrackColor: context.jf.brand,
                                    inactiveTrackColor: Colors.white24,
                                    thumbColor: Colors.white,
                                    overlayColor: Colors.white.withAlpha(50),
                                  ),
                                  child: Slider(
                                    value: duration.inMilliseconds > 0
                                        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
                                        : 0,
                                    onChanged: (v) {
                                      ctrl.seekTo(Duration(
                                          milliseconds: (v * duration.inMilliseconds).round()));
                                      _scheduleHide();
                                    },
                                    onChangeStart: (_) => _hideTimer?.cancel(),
                                    onChangeEnd: (_) => _scheduleHide(),
                                  ),
                                ),
                              ),
                              Text(
                                _fmt(duration),
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                              const SizedBox(width: 12),
                              GestureDetector(
                                onTap: () {
                                  ctrl.setVolume(isMuted ? 1.0 : 0.0);
                                  setState(() {});
                                  _scheduleHide();
                                },
                                child: Icon(
                                  isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                  color: Colors.white,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 16),
                              GestureDetector(
                                onTap: () => Navigator.of(context).pop(),
                                child: const Icon(Icons.fullscreen_exit_rounded,
                                    color: Colors.white, size: 26),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Helper widgets ───────────────────────────────────────────────────────────

class _CtrlBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final double size;
  const _CtrlBtn({required this.icon, required this.onTap, required this.size});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, color: Colors.white, size: size,
            shadows: const [Shadow(color: Colors.black54, blurRadius: 0)]),
      ),
    );
  }
}

class _BigCtrlBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _BigCtrlBtn({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white, size: 38,
              shadows: const [Shadow(color: Colors.black54, blurRadius: 0)]),
          const SizedBox(height: 2),
          Text(context.l10n.text(label),
              style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

class _IconChip extends StatelessWidget {
  final IconData icon;
  final double size;
  const _IconChip({required this.icon, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.black38,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(icon, color: Colors.white, size: size),
    );
  }
}

class _WatchChip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: context.jf.brand.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.play_arrow_rounded, size: 14, color: context.jf.brand),
          SizedBox(width: 2),
          Text(context.l10n.text('Watch'), style: TextStyle(fontSize: 11, color: context.jf.brand, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _PlayPlaceholder extends StatelessWidget {
  const _PlayPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      height: 54,
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A2E),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Icon(Icons.play_circle_outline, color: Colors.white54, size: 28),
    );
  }
}
