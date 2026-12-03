import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/l10n/error_text.dart';
import '../../../salon/data/salon_provider.dart';
import '../../data/reviews_provider.dart';
import '../../../../core/widgets/state_view.dart';

class SalonReviewsScreen extends ConsumerStatefulWidget {
  const SalonReviewsScreen({super.key});

  @override
  ConsumerState<SalonReviewsScreen> createState() => _SalonReviewsScreenState();
}

class _SalonReviewsScreenState extends ConsumerState<SalonReviewsScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);
    final reviewsAsync = ref.watch(reviewsProvider);
    final salonAsync = ref.watch(salonProvider);

    return Scaffold(
      appBar: AppBar(title: Text(s.reviewsTitle)),
      body: reviewsAsync.when(
        loading: () => const SkeletonList(count: 4, itemHeight: 110),
        error: (e, _) => ErrorState(
          message: errorText(s, e),
          onRetry: () => ref.read(reviewsProvider.notifier).refresh(),
        ),
        data: (feed) {
          final filtered = switch (_filter) {
            'unreplied' => feed.reviews.where((r) => !r.hasReply).toList(),
            'replied' => feed.reviews.where((r) => r.hasReply).toList(),
            _ => feed.reviews,
          };
          final salon = salonAsync.asData?.value;
          final avgRating = salon?.ratingAvg ?? 0.0;
          final totalCount = salon?.reviewCount ?? feed.total;
          final unrepliedCount = feed.reviews.where((r) => !r.hasReply).length;

          return RefreshIndicator(
            onRefresh: () => ref.read(reviewsProvider.notifier).refresh(),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  color: c.surface,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _statItem(avgRating.toStringAsFixed(1), s.reviewsAvg, Icons.star, c.starFilled, c),
                      Container(width: 1, height: 36, color: c.surfaceVariant),
                      _statItem('$totalCount', s.reviewsTotal, Icons.rate_review, c.primary, c),
                      Container(width: 1, height: 36, color: c.surfaceVariant),
                      _statItem('$unrepliedCount', s.reviewsUnanswered, Icons.reply, c.warning, c),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      _filterChip(s.all, 'all', c),
                      const SizedBox(width: 8),
                      _filterChip(s.reviewsUnanswered, 'unreplied', c),
                      const SizedBox(width: 8),
                      _filterChip(s.reviewsAnswered, 'replied', c),
                    ],
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(child: Text(s.noReviewsFound, style: TextStyle(color: c.textSecondary)))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: filtered.length + (feed.hasMore ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == filtered.length) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 16),
                                child: Center(
                                  child: TextButton(
                                    onPressed: () => ref.read(reviewsProvider.notifier).loadMore(),
                                    child: Text('${s.loadMore} (${feed.total - filtered.length})'),
                                  ),
                                ),
                              );
                            }
                            final review = filtered[index];
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _ReviewCard(
                                review: review,
                                onReply: () => _showReplyDialog(review, s),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _statItem(String value, String label, IconData icon, Color color, AppColors c) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 4),
            Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          ],
        ),
        Text(label, style: TextStyle(fontSize: 11, color: c.textSecondary)),
      ],
    );
  }

  Widget _filterChip(String label, String value, AppColors c) {
    final isSelected = _filter == value;
    return GestureDetector(
      onTap: () => setState(() => _filter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? c.primary : c.surface,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: isSelected ? c.primary : c.secondaryDark),
        ),
        child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: isSelected ? c.onPrimary : c.textSecondary)),
      ),
    );
  }

  void _showReplyDialog(SalonReview review, S s) {
    final ctrl = TextEditingController(text: review.replyText ?? '');
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(2)),
        title: Text(s.replyDialogTitle(review.customerName.isEmpty ? s.customerFallback : review.customerName)),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          maxLength: 500,
          decoration: InputDecoration(hintText: s.replyHint, border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(s.cancel)),
          ElevatedButton(
            onPressed: () async {
              if (ctrl.text.trim().isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ref.read(reviewsProvider.notifier).reply(review.id, ctrl.text.trim());
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s.replySent)));
              } catch (e) {
                if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorText(s, e)), backgroundColor: AppColors.of(context).error));
              }
            },
            child: Text(s.send),
          ),
        ],
      ),
    );
  }
}

/// İki harfe kadar baş harf; boş/kısa adlarda güvenli (#21).
String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  final two = parts.take(2).map((p) => p.substring(0, 1)).join();
  return two.toUpperCase();
}

class _ReviewCard extends StatelessWidget {
  final SalonReview review;
  final VoidCallback onReply;

  const _ReviewCard({required this.review, required this.onReply});

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = S.of(context);
    // #21 — ad yoksa yerelleştirilmiş "Müşteri"; baş harf hesabı boş adda patlamaz.
    final customerName = review.customerName.isEmpty ? s.customerFallback : review.customerName;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: review.hasReply ? c.surfaceVariant : c.warning.withValues(alpha: 0.3)),
        boxShadow: [BoxShadow(color: c.shadowCard, blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: c.secondary,
                child: Text(
                  _initials(customerName),
                  style: TextStyle(fontSize: 12, color: c.primary, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(customerName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    if (review.serviceName != null)
                      Text(review.serviceName!, style: TextStyle(fontSize: 11, color: c.textSecondary)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Row(
                    children: List.generate(5, (i) => Icon(
                      Icons.star,
                      size: 13,
                      color: i < review.rating.round() ? c.starFilled : c.surfaceVariant,
                    )),
                  ),
                  Text(
                    DateFormat('dd MMM yyyy', s.isEn ? 'en_US' : 'tr_TR').format(review.createdAt),
                    style: TextStyle(fontSize: 10, color: c.textHint),
                  ),
                ],
              ),
            ],
          ),
          if (review.comment != null && review.comment!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(review.comment!, style: TextStyle(fontSize: 13, color: c.textSecondary)),
          ],
          if (review.hasReply) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.secondary,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.reply, size: 14, color: c.primary),
                  const SizedBox(width: 6),
                  Expanded(child: Text(review.replyText!, style: TextStyle(fontSize: 12, color: c.primaryDark))),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: onReply,
              icon: const Icon(Icons.edit_outlined, size: 14),
              label: Text(s.editReply, style: const TextStyle(fontSize: 12)),
            ),
          ] else ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: onReply,
              icon: const Icon(Icons.reply, size: 14),
              label: Text(s.reply, style: const TextStyle(fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}
