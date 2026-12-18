import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../providers/social_provider.dart';
import '../../../core/app_language.dart';

class SocialScreen extends ConsumerStatefulWidget {
  const SocialScreen({super.key});

  @override
  ConsumerState<SocialScreen> createState() => _SocialScreenState();
}

class _SocialScreenState extends ConsumerState<SocialScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(socialProvider.notifier).load();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(socialProvider);

    return Scaffold(
      extendBody: true,
      extendBodyBehindAppBar: true,
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Full-screen paged content ──────────────────────────────
          state.isLoading
              ? Center(
                  child: CircularProgressIndicator(color: context.jf.brand))
              : state.error != null
                  ? _ErrorView(
                      message: state.error!,
                      onRetry: () =>
                          ref.read(socialProvider.notifier).load(),
                    )
                  : TabBarView(
                      controller: _tabController,
                      physics: const NeverScrollableScrollPhysics(),
                      children: [
                        _ReelPageView(
                          posts: state.posts
                              .where((p) => p.category == 'HIGHLIGHT')
                              .toList(),
                          emptyText: 'No highlights yet\nBe the best hero!',
                        ),
                        _ReelPageView(
                          posts: state.posts
                              .where((p) => p.category == 'CELEBRATION')
                              .toList(),
                          emptyText: 'No celebrations yet\nKeep up the great work!',
                        ),
                      ],
                    ),

          // ── Top gradient + tabs overlay ───────────────────────────
          Positioned(
            top: 0, left: 0, right: 0,
            child: _TopOverlay(tabController: _tabController),
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNav(current: AppTab.social),
    );
  }
}

// ── Top overlay (gradient + tabs) ────────────────────────────────────────────

class _TopOverlay extends StatelessWidget {
  final TabController tabController;
  const _TopOverlay({required this.tabController});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black.withAlpha(180), Colors.transparent],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 0),
              child: Text(context.l10n.text('Social'),
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.3,
                ),
              ),
            ),
            TabBar(
              controller: tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white54,
              indicatorColor: Colors.white,
              indicatorSize: TabBarIndicatorSize.label,
              dividerColor: Colors.transparent,
              labelStyle: TextStyle(
                  fontWeight: FontWeight.w700, fontSize: 14),
              tabs: [
                Tab(text: '🏆  ${context.l10n.text('Highlights')}'),
                Tab(text: '🎉  ${context.l10n.text('Celebrations')}'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Vertical reel pager ───────────────────────────────────────────────────────

class _ReelPageView extends StatefulWidget {
  final List<SocialPostModel> posts;
  final String emptyText;
  const _ReelPageView({required this.posts, required this.emptyText});

  @override
  State<_ReelPageView> createState() => _ReelPageViewState();
}

class _ReelPageViewState extends State<_ReelPageView> {
  final PageController _controller = PageController();
  int _currentPage = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.posts.isEmpty) {
      return Center(
        child: Text(
          widget.emptyText,
          textAlign: TextAlign.center,
          style: const TextStyle(
              color: Colors.white54, fontSize: 16, height: 1.6),
        ),
      );
    }

    return PageView.builder(
      controller: _controller,
      scrollDirection: Axis.vertical,
      itemCount: widget.posts.length,
      onPageChanged: (i) => setState(() => _currentPage = i),
      itemBuilder: (_, i) => _ReelPage(
        post: widget.posts[i],
        isActive: i == _currentPage,
        pageIndex: i,
        totalPages: widget.posts.length,
      ),
    );
  }
}

// ── Single full-screen reel page ──────────────────────────────────────────────

class _ReelPage extends StatefulWidget {
  final SocialPostModel post;
  final bool isActive;
  final int pageIndex;
  final int totalPages;

  const _ReelPage({
    required this.post,
    required this.isActive,
    required this.pageIndex,
    required this.totalPages,
  });

  @override
  State<_ReelPage> createState() => _ReelPageState();
}

class _ReelPageState extends State<_ReelPage> {
  VideoPlayerController? _videoCtrl;
  bool _videoReady = false;
  bool _showPlayIcon = false; // brief visible pulse when paused/played
  bool _muted = false;

  @override
  void initState() {
    super.initState();
    if (widget.post.isVideo && widget.post.videoUrl != null) {
      _initVideo();
    }
  }

  Future<void> _initVideo() async {
    _videoCtrl = VideoPlayerController.networkUrl(
      Uri.parse(widget.post.videoUrl!),
    );
    _videoCtrl!.addListener(_onVideoUpdate);
    _videoCtrl!.setLooping(true);
    await _videoCtrl!.initialize();
    if (!mounted) return;
    setState(() => _videoReady = true);
    if (widget.isActive) _videoCtrl!.play();
  }

  void _onVideoUpdate() {
    if (mounted) setState(() {});
  }

  @override
  void didUpdateWidget(_ReelPage old) {
    super.didUpdateWidget(old);
    if (widget.isActive && !old.isActive) {
      _videoCtrl?.play();
    } else if (!widget.isActive && old.isActive) {
      _videoCtrl?.pause();
    }
  }

  @override
  void dispose() {
    _videoCtrl?.removeListener(_onVideoUpdate);
    _videoCtrl?.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    if (_videoCtrl == null) return;
    HapticFeedback.lightImpact();
    if (_videoCtrl!.value.isPlaying) {
      _videoCtrl!.pause();
    } else {
      _videoCtrl!.play();
    }
    setState(() => _showPlayIcon = true);
    Future.delayed(const Duration(milliseconds: 800),
        () { if (mounted) setState(() => _showPlayIcon = false); });
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    _videoCtrl?.setVolume(_muted ? 0 : 1);
  }

  @override
  Widget build(BuildContext context) {
    final screenH = MediaQuery.of(context).size.height;
    final bottomInset =
        MediaQuery.of(context).padding.bottom + 72; // clear bottom nav

    return GestureDetector(
      onTap: widget.post.isVideo ? _togglePlayPause : null,
      child: SizedBox(
        height: screenH,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Background ───────────────────────────────────────────
            _Background(
              post: widget.post,
              videoCtrl: _videoCtrl,
              videoReady: _videoReady,
            ),

            // ── Bottom gradient ───────────────────────────────────────
            Positioned(
              bottom: 0, left: 0, right: 0,
              child: Container(
                height: 320,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [
                      Colors.black.withAlpha(210),
                      Colors.black.withAlpha(100),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.5, 1],
                  ),
                ),
              ),
            ),

            // ── Metadata overlay ──────────────────────────────────────
            Positioned(
              bottom: bottomInset,
              left: 16,
              right: 72,
              child: _MetaOverlay(post: widget.post),
            ),

            // ── Right action column ───────────────────────────────────
            Positioned(
              bottom: bottomInset + 4,
              right: 12,
              child: _ActionColumn(
                isVideo: widget.post.isVideo,
                muted: _muted,
                isPlaying: _videoCtrl?.value.isPlaying ?? false,
                onMuteToggle: widget.post.isVideo ? _toggleMute : null,
              ),
            ),

            // ── Video progress bar ─────────────────────────────────────
            if (widget.post.isVideo && _videoReady && _videoCtrl != null)
              Positioned(
                bottom: bottomInset - 4,
                left: 0,
                right: 0,
                child: VideoProgressIndicator(
                  _videoCtrl!,
                  allowScrubbing: true,
                  padding: EdgeInsets.zero,
                  colors: VideoProgressColors(
                    playedColor: context.jf.brand,
                    bufferedColor: Colors.white24,
                    backgroundColor: Colors.white12,
                  ),
                ),
              ),

            // ── Play/pause pulse icon ─────────────────────────────────
            if (_showPlayIcon)
              Center(
                child: AnimatedOpacity(
                  opacity: _showPlayIcon ? 1 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _videoCtrl?.value.isPlaying ?? false
                          ? Icons.play_arrow_rounded
                          : Icons.pause_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),

            // ── Page counter ──────────────────────────────────────────
            Positioned(
              top: MediaQuery.of(context).padding.top + 120,
              right: 16,
              child: Text(
                '${widget.pageIndex + 1} / ${widget.totalPages}',
                style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 12,
                    fontWeight: FontWeight.w500),
              ),
            ),

            // ── Swipe hint (first page only) ──────────────────────────
            if (widget.pageIndex == 0 && widget.totalPages > 1)
              Positioned(
                bottom: bottomInset + 60,
                left: 0,
                right: 0,
                child: Column(
                  children: [
                    Icon(Icons.keyboard_arrow_up_rounded,
                        color: Colors.white38, size: 24),
                    Text(context.l10n.text('Swipe up'),
                        style: TextStyle(
                            color: Colors.white38,
                            fontSize: 11)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Background widget (image or video) ───────────────────────────────────────

class _Background extends StatelessWidget {
  final SocialPostModel post;
  final VideoPlayerController? videoCtrl;
  final bool videoReady;

  const _Background({
    required this.post,
    required this.videoCtrl,
    required this.videoReady,
  });

  @override
  Widget build(BuildContext context) {
    // Video
    if (post.isVideo) {
      if (videoReady && videoCtrl != null) {
        return FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: videoCtrl!.value.size.width,
            height: videoCtrl!.value.size.height,
            child: VideoPlayer(videoCtrl!),
          ),
        );
      }
      return Container(
        color: Colors.black,
        child: Center(
            child: CircularProgressIndicator(color: context.jf.brand, strokeWidth: 2)),
      );
    }

    // Image
    if (post.imageUrl != null) {
      return CachedNetworkImage(
        imageUrl: post.imageUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        placeholder: (_, __) => Container(
          color: const Color(0xFF1A1A2E),
          child: Center(
              child: CircularProgressIndicator(color: context.jf.brand, strokeWidth: 2)),
        ),
        errorWidget: (_, __, ___) => _NoMediaBackground(post: post),
      );
    }

    // No media → stylised gradient background
    return _NoMediaBackground(post: post);
  }
}

class _NoMediaBackground extends StatelessWidget {
  final SocialPostModel post;
  const _NoMediaBackground({required this.post});

  @override
  Widget build(BuildContext context) {
    final isHighlight = post.category == 'HIGHLIGHT';
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isHighlight
              ? [const Color(0xFF5C2A78), context.jf.brand, const Color(0xFFF59E0B)]
              : [const Color(0xFF1A5C2A), context.jf.success],
        ),
      ),
      child: Center(
        child: Opacity(
          opacity: 0.15,
          child: Icon(
            isHighlight ? Icons.emoji_events : Icons.celebration,
            size: 200,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

// ── Bottom metadata overlay ───────────────────────────────────────────────────

class _MetaOverlay extends StatelessWidget {
  final SocialPostModel post;
  const _MetaOverlay({required this.post});

  @override
  Widget build(BuildContext context) {
    final isHighlight = post.category == 'HIGHLIGHT';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Category + date row
        Row(
          children: [
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: (isHighlight
                        ? const Color(0xFFF59E0B)
                        : context.jf.success)
                    .withAlpha(40),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: (isHighlight
                      ? const Color(0xFFF59E0B)
                      : context.jf.success).withAlpha(120),
                ),
              ),
              child: Text(context.l10n.text(isHighlight ? '🏆  Highlight' : '🎉  Celebration'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: isHighlight
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFF66DE8A),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(context.l10n.text(DateFormat('dd MMM').format(post.createdAt)),
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
        ),

        const SizedBox(height: 10),

        // Title
        Text(
          post.title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            shadows: [Shadow(color: Colors.black54, blurRadius: 0)],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),

        // Hero name
        if (post.heroName != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              const Icon(Icons.person_outline,
                  size: 14, color: Colors.white70),
              const SizedBox(width: 4),
              Text(
                post.heroName!,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],

        // Body text
        if (post.body != null && post.body!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            post.body!,
            style: const TextStyle(
                color: Colors.white60, fontSize: 13, height: 1.4),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ],
    );
  }
}

// ── Right action column ───────────────────────────────────────────────────────

class _ActionColumn extends StatelessWidget {
  final bool isVideo;
  final bool muted;
  final bool isPlaying;
  final VoidCallback? onMuteToggle;

  const _ActionColumn({
    required this.isVideo,
    required this.muted,
    required this.isPlaying,
    required this.onMuteToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isVideo && onMuteToggle != null) ...[
          _ActionBtn(
            icon: muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
            label: muted ? 'Unmute' : 'Mute',
            onTap: onMuteToggle!,
          ),
          const SizedBox(height: 16),
        ],
        _ActionBtn(
          icon: Icons.share_outlined,
          label: 'Share',
          onTap: () {},
        ),
      ],
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ActionBtn(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: context.jf.outline.withAlpha(31),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(height: 4),
          Text(context.l10n.text(label),
              style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

// ── Error view ────────────────────────────────────────────────────────────────

class _ErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  const _ErrorView({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.wifi_off, size: 48, color: Colors.white54),
          const SizedBox(height: 12),
          Text(context.l10n.text(message),
              style: const TextStyle(color: Colors.white54),
              textAlign: TextAlign.center),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: onRetry,
            style: ElevatedButton.styleFrom(
                backgroundColor: context.jf.brandFill, foregroundColor: Colors.white),
            child: Text(context.l10n.text('Retry')),
          ),
        ],
      ),
    );
  }
}
