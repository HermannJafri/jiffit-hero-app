import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:intl/intl.dart';
import '../../../core/theme.dart';
import '../../certificates/providers/certificates_provider.dart';
import '../../../core/app_language.dart';

class CertificatesScreen extends ConsumerWidget {
  const CertificatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final certs = ref.watch(certificatesProvider);

    return Scaffold(
      backgroundColor: context.jf.bg,
      appBar: AppBar(
        backgroundColor: context.jf.surface,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, size: 20, color: context.jf.textPrimary),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(context.l10n.text('Certificates'),
            style: TextStyle(color: context.jf.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        centerTitle: false,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(1),
          child: Divider(height: 1, color: context.jf.divider),
        ),
      ),
      body: RefreshIndicator(
        color: context.jf.brand,
        onRefresh: () async {
          ref.invalidate(certificatesProvider);
          await ref.read(certificatesProvider.future);
        },
        child: certs.when(
          loading: () => Center(child: CircularProgressIndicator(color: context.jf.brand)),
          error: (e, _) => ListView(children: [
            const SizedBox(height: 200),
            Center(child: Text(context.l10n.text('Failed to load certificates'),
                style: TextStyle(color: context.jf.textSecondary))),
          ]),
          data: (list) {
            if (list.isEmpty) return const _Empty();
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (_, i) => _CertCard(cert: list[i]),
            );
          },
        ),
      ),
    );
  }
}

class _CertCard extends StatelessWidget {
  final CertificateModel cert;
  const _CertCard({required this.cert});

  Future<void> _open() async {
    final url = Uri.parse(cert.fileUrl);
    await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('MMM d, yyyy');
    final isExpired = cert.validUntil != null && cert.validUntil!.isBefore(DateTime.now());

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: context.jf.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.jf.divider),
        boxShadow: [
          BoxShadow(color: context.jf.hardShadow, blurRadius: 0, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Preview / icon
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: cert.isPdf
                    ? Container(
                        width: 56, height: 56,
                        decoration: BoxDecoration(
                          color: context.jf.dangerSoft,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(Icons.picture_as_pdf, size: 30, color: context.jf.danger),
                      )
                    : CachedNetworkImage(
                        imageUrl: cert.thumbnailUrl ?? cert.fileUrl,
                        width: 56, height: 56, fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => Container(
                          width: 56, height: 56,
                          decoration: BoxDecoration(
                            color: context.jf.brand.withAlpha(20),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(Icons.workspace_premium_outlined, color: context.jf.brand, size: 28),
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cert.title,
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
                    if (cert.description != null && cert.description!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(cert.description!,
                          maxLines: 2, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: context.jf.textSecondary, height: 1.4)),
                    ],
                    const SizedBox(height: 6),
                    if (cert.issuedDate != null)
                      Text('Issued: ${fmt.format(cert.issuedDate!)}',
                          style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                    if (cert.validUntil != null)
                      Row(children: [
                        Text('Valid Until: ${fmt.format(cert.validUntil!)}',
                            style: TextStyle(fontSize: 12, color: context.jf.textSecondary)),
                        if (isExpired) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: context.jf.dangerSoft,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(context.l10n.text('Expired'),
                                style: TextStyle(fontSize: 10, color: context.jf.danger, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ]),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _open,
                  icon: Icon(cert.isPdf ? Icons.visibility_outlined : Icons.image_outlined, size: 18),
                  label: Text(context.l10n.text(cert.isPdf ? 'View PDF' : 'View Image')),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: context.jf.brand,
                    side: BorderSide(color: context.jf.brand),
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _open,
                  icon: const Icon(Icons.download_outlined, size: 18),
                  label: Text(context.l10n.text('Download')),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: context.jf.brandFill,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(42),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.workspace_premium_outlined, size: 72, color: context.jf.brand.withAlpha(100)),
          const SizedBox(height: 16),
          Text(context.l10n.text('No certificates yet'),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: context.jf.textPrimary)),
          const SizedBox(height: 8),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(context.l10n.text('Your training and achievement certificates will appear here once the team uploads them.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: context.jf.textSecondary, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
