import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../../core/app_language.dart';
import '../providers/assets_provider.dart';

/// Company equipment currently with this hero.
///
/// Deliberately separate from My Orders. An order is something the hero bought
/// and was charged for; this is something they were lent and owe nothing for,
/// and that difference is the whole reason returnable assets exist. Putting a
/// drill in the same list as a shirt would invite the reading that both come
/// off their pay.
class MyAssetsScreen extends ConsumerWidget {
  const MyAssetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assets = ref.watch(myAssetsProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          context.l10n.text('My Equipment'),
          style: TextStyle(
            color: context.jf.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async => ref.refresh(myAssetsProvider.future),
        child: assets.when(
          loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (_, _) => _Message(
            icon: Icons.wifi_off_rounded,
            title: context.l10n.text('Could not load your equipment'),
            body: context.l10n.text('Pull down to try again.'),
          ),
          data: (list) {
            if (list.isEmpty) {
              return _Message(
                icon: Icons.handyman_outlined,
                title: context.l10n.text('Nothing with you right now'),
                body: context.l10n.text(
                  'Tools the office lends you will appear here. They cost you nothing — '
                  'they just have to come back.',
                ),
              );
            }
            return ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
              itemCount: list.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (ctx, index) {
                if (index == list.length) return const _FooterNote();
                return _AssetCard(asset: list[index]);
              },
            );
          },
        ),
      ),
    );
  }
}

class _AssetCard extends StatelessWidget {
  final MyAssetModel asset;
  const _AssetCard({required this.asset});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 58,
              height: 58,
              child: asset.imageUrl != null
                  ? CachedNetworkImage(
                      imageUrl: asset.imageUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, _, _) => _Placeholder(),
                    )
                  : _Placeholder(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  asset.productName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: context.jf.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${asset.assetCode}'
                  '${asset.serialNumber != null ? ' · ${asset.serialNumber}' : ''}',
                  style: TextStyle(fontSize: 12, color: context.jf.textSecondary),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Chip(
                      label: context.l10n.text('With you'),
                      color: context.jf.brand,
                    ),
                    if (asset.issuedAt != null)
                      _Chip(
                        label: '${context.l10n.text('Since')} '
                            '${DateFormat('d MMM yyyy').format(asset.issuedAt!)}',
                        color: context.jf.textSecondary,
                      ),
                    if (asset.hubName.isNotEmpty)
                      _Chip(label: asset.hubName, color: context.jf.textSecondary),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
        color: context.jf.brand.withAlpha(15),
        child: Icon(Icons.handyman_outlined, color: context.jf.brand),
      );
}

class _Chip extends StatelessWidget {
  final String label;
  final Color color;
  const _Chip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withAlpha(22),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Says the thing a hero most needs to know, where they will read it.
class _FooterNote extends StatelessWidget {
  const _FooterNote();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(
        context.l10n.text(
          'Nothing here comes off your pay. Hand each item back at your hub when you are '
          'done with it, or when you leave.',
        ),
        style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.5),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;
  const _Message({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(32, 96, 32, 32),
      children: [
        Icon(icon, size: 56, color: context.jf.textSecondary),
        const SizedBox(height: 16),
        Text(
          title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: context.jf.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          body,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
        ),
      ],
    );
  }
}
