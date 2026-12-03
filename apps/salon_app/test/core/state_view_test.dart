import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:salon_app/core/widgets/state_view.dart';

/// #20 — hata dalı ham istisna değil, aktif dilde cümle gösterir.
Widget localizedHarness(String lang, Widget child) => MaterialApp(
      locale: Locale(lang),
      supportedLocales: const [Locale('tr'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    );


void main() {
  group('AsyncStateView', () {
    testWidgets('loading durumunda skeleton gösterir', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AsyncStateView<String>(
            value: const AsyncLoading(),
            data: (v) => Text(v),
            skeleton: const SkeletonList(count: 2, itemHeight: 40),
          ),
        ),
      );
      expect(find.byType(SkeletonList), findsOneWidget);
      expect(find.byType(Skeleton), findsNWidgets(2));
    });

    testWidgets('error durumunda retry butonu var ve çalışıyor', (tester) async {
      int retries = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: AsyncStateView<String>(
            value: AsyncError(Exception('network'), StackTrace.current),
            data: (v) => Text(v),
            onRetry: () => retries++,
          ),
        ),
      );

      expect(find.byType(ErrorState), findsOneWidget);
      await tester.tap(find.byType(ElevatedButton));
      expect(retries, 1);
    });

    testWidgets('boş liste EmptyState gösterir', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: AsyncStateView<List<String>>(
            value: const AsyncData(<String>[]),
            data: (list) => Text('data'),
            isEmpty: (list) => list.isEmpty,
            empty: const EmptyState(message: 'Boş'),
          ),
        ),
      );

      expect(find.byType(EmptyState), findsOneWidget);
      expect(find.text('Boş'), findsOneWidget);
      expect(find.text('data'), findsNothing);
    });
  });

  group('AsyncStateView hata metni (#20)', () {
    DioException connectionError() => DioException(
          requestOptions: RequestOptions(path: '/salons/owner/my-salons'),
          type: DioExceptionType.connectionError,
        );

    testWidgets('bağlantı hatası Türkçe cümle gösterir, ham istisna yok', (tester) async {
      await tester.pumpWidget(
        localizedHarness(
          'tr',
          AsyncStateView<String>(
            value: AsyncError(connectionError(), StackTrace.current),
            data: (v) => Text(v),
          ),
        ),
      );

      expect(find.text('Bağlantı kurulamadı. İnternetinizi kontrol edip tekrar deneyin.'),
          findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
    });

    testWidgets('aynı hata İngilizce arayüzde İngilizce cümle gösterir', (tester) async {
      await tester.pumpWidget(
        localizedHarness(
          'en',
          AsyncStateView<String>(
            value: AsyncError(connectionError(), StackTrace.current),
            data: (v) => Text(v),
          ),
        ),
      );

      expect(find.text('No connection. Check your internet and try again.'), findsOneWidget);
      expect(find.textContaining('DioException'), findsNothing);
    });

    testWidgets('sunucunun doğrulama mesajı hata metni olarak basılır', (tester) async {
      final options = RequestOptions(path: '/salons/s1/services');
      final error = DioException(
        requestOptions: options,
        type: DioExceptionType.badResponse,
        response: Response<dynamic>(
          requestOptions: options,
          statusCode: 400,
          data: {
            'success': false,
            'message': 'Süre 5-480 arasında olmalı',
          },
        ),
      );

      await tester.pumpWidget(
        localizedHarness(
          'tr',
          AsyncStateView<String>(
            value: AsyncError(error, StackTrace.current),
            data: (v) => Text(v),
          ),
        ),
      );

      expect(find.text('Süre 5-480 arasında olmalı'), findsOneWidget);
    });
  });

  group('EmptyState', () {
    testWidgets('aksiyon butonu sadece verildiğinde görünür', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: EmptyState(message: 'Henüz bir şey yok')),
      );
      expect(find.byType(TextButton), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          home: EmptyState(
            message: 'Henüz bir şey yok',
            actionLabel: 'Ekle',
            onAction: () {},
          ),
        ),
      );
      expect(find.byType(TextButton), findsOneWidget);
      expect(find.text('Ekle'), findsOneWidget);
    });
  });
}
