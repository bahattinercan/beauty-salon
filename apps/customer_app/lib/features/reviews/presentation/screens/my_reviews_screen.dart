import 'package:flutter/material.dart';
import '../../../../core/extensions/datetime_extensions.dart';
import '../../../../core/extensions/error_extensions.dart';
import '../../../../core/widgets/h_scroll.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../../core/network/media_url.dart';
import '../../../../core/widgets/state_view.dart';
import '../../domain/entities/review.dart';
import '../providers/my_reviews_provider.dart';
import '../../../../app/route_names.dart';

// ── Screen ───────────────────────────────────────────────────────────────────

class MyReviewsScreen extends ConsumerWidget {
  const MyReviewsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = AppColors.of(context);
    final s = S.of(context);
    final reviewsAsync = ref.watch(myReviewsProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(s.profileMyReviews),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: reviewsAsync.when(
        loading: () => const SkeletonList(count: 3, itemHeight: 110),
        error: (e, _) => ErrorState(
          message: '${s.reviewsLoadFailed}: ${e.localizedMessage(context)}',
          onRetry: () => ref.invalidate(myReviewsProvider),
        ),
        data: (reviews) {
          if (reviews.isEmpty) {
            return EmptyState(
              message: s.reviewsEmpty,
              icon: Icons.rate_review_outlined,
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: reviews.length,
            itemBuilder: (context, index) => _ReviewCard(review: reviews[index]),
          );
        },
      ),
    );
  }
}

// ── Card ─────────────────────────────────────────────────────────────────────

class _ReviewCard extends StatelessWidget {
  final Review review;

  const _ReviewCard({required this.review});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final s = S.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GestureDetector(
        onTap: () => context.pushNamed(RouteNames.salonDetail, pathParameters: {'id': review.salonId}),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              BoxShadow(color: colors.shadowRaised, blurRadius: 10, offset: const Offset(0, 2)),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(color: colors.secondary, borderRadius: BorderRadius.circular(4)),
                    child: review.salonLogoUrl != null
                        ? ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: Image.network(
                              resolveMediaUrl(review.salonLogoUrl),
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Icon(Icons.spa, color: colors.primary, size: 20),
                            ),
                          )
                        : Icon(Icons.spa, color: colors.primary, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(review.salonName, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                        Text(review.createdAt.timeAgo(s), style: TextStyle(fontSize: 11, color: colors.textHint)),
                      ],
                    ),
                  ),
                  Row(
                    children: List.generate(5, (i) => Icon(
                      i < review.rating ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 16,
                      color: i < review.rating ? colors.starFilled : colors.starEmpty,
                    )),
                  ),
                ],
              ),
              if (review.comment != null) ...[
                const SizedBox(height: 10),
                Text(review.comment!, style: TextStyle(fontSize: 13, color: colors.textPrimary, height: 1.4)),
              ],
              if (review.images.isNotEmpty) ...[
                const SizedBox(height: 10),
                HScroll(
                  height: 88,
                  builder: (context, controller) => ListView(
                    controller: controller,
                    scrollDirection: Axis.horizontal,
                    children: review.images.map((url) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.network(
                          resolveMediaUrl(url),
                          width: 88,
                          height: 88,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Container(
                            width: 88,
                            height: 88,
                            color: colors.secondary,
                            child: Icon(Icons.image, color: colors.primary),
                          ),
                        ),
                      ),
                    )).toList(),
                  ),
                ),
              ],
              if (review.salonReply != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.secondary.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.store, size: 13, color: colors.primary),
                          const SizedBox(width: 5),
                          Text(s.reviewsSalonReply,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colors.primary)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(review.salonReply!, style: TextStyle(fontSize: 12, color: colors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
