import 'dart:io';

import 'package:dating/Logic/cubits/language_cubit/language_bloc.dart';
import 'package:dating/Logic/cubits/litedark/lite_dark_cubit.dart';
import 'package:dating/core/routes.dart';
import 'package:dating/data/models/faqmodel.dart';
import 'package:dating/language/localization/app_localization_setup.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/profileScreen/faqpage.dart';
import 'package:dating/presentation/screens/other/profileScreen/pagelist.dart';
import 'package:dating/presentation/screens/other/profileScreen/profile_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('ThemeBloc persistence', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('persists dark and light mode across fresh ThemeBloc instances', () async {
      final bloc1 = ThemeBloc();
      addTearDown(bloc1.close);
      await bloc1.loadSavedTheme();
      expect(bloc1.state.isDark, isFalse);

      await bloc1.setDarkMode(true);
      expect(bloc1.state.isDark, isTrue);
      expect(await getTheme(), 'dark');

      final bloc2 = ThemeBloc();
      addTearDown(bloc2.close);
      await bloc2.loadSavedTheme();
      expect(bloc2.state.isDark, isTrue);

      await bloc2.setDarkMode(false);
      expect(bloc2.state.isDark, isFalse);
      expect(await getTheme(), 'lite');
    });
  });

  group('LanguageCubit persistence & assets', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    test('every supported language option maps to an existing JSON bundle and flag asset', () {
      expect(LanguageCubit.supportedOptions.length, 8);
      for (final option in LanguageCubit.supportedOptions) {
        expect(
          File('lang/${option.code}.json').existsSync(),
          isTrue,
          reason: 'Missing lang/${option.code}.json for ${option.label}',
        );
        expect(
          File(option.flagAsset).existsSync(),
          isTrue,
          reason: 'Missing flag asset ${option.flagAsset} for ${option.label}',
        );
      }
    });

    test('persists selected language code across reloads and supports legacy index', () async {
      final cubit1 = LanguageCubit();
      addTearDown(cubit1.close);
      await cubit1.selectByCode('hi');
      expect(cubit1.state.locale.languageCode, 'hi');
      expect(cubit1.selectedIndex, 3);

      final cubit2 = LanguageCubit();
      addTearDown(cubit2.close);
      await cubit2.loadSavedLanguage();
      expect(cubit2.state.locale.languageCode, 'hi');

      // Legacy int preference fallback when language_code is absent
      SharedPreferences.setMockInitialValues({'valuelangauge': 1});
      final cubit3 = LanguageCubit();
      addTearDown(cubit3.close);
      await cubit3.loadSavedLanguage();
      expect(cubit3.state.locale.languageCode, 'es');
    });

    test('localeResolutionCallback matches languageCode with country tags and falls back safely', () {
      expect(
        AppLocalizationSetup.localeResolutionCallback(
          const Locale('hi', 'IN'),
          AppLocalizationSetup.supportedLanguage,
        ),
        const Locale('hi'),
      );
      expect(
        AppLocalizationSetup.localeResolutionCallback(
          const Locale('es', 'MX'),
          AppLocalizationSetup.supportedLanguage,
        ),
        const Locale('es'),
      );
      expect(
        AppLocalizationSetup.localeResolutionCallback(
          null,
          AppLocalizationSetup.supportedLanguage,
        ),
        const Locale('en'),
      );
      expect(
        AppLocalizationSetup.localeResolutionCallback(
          const Locale('fr', 'FR'),
          AppLocalizationSetup.supportedLanguage,
        ),
        const Locale('en'),
      );
    });
  });

  group('FAQ & Legal Pages routing and UI states', () {
    test('FaqPage route is registered in Routes.onGenerateRoute', () {
      final route = Routes.onGenerateRoute(const RouteSettings(name: FaqPage.faqRoute));
      expect(route, isNotNull);
    });

    testWidgets('FaqPage renders FAQ items and expands answers cleanly', (tester) async {
      final profileProvider = ProfileProvider();
      profileProvider.faqModel = FaqModel(
        faqData: [
          FaqDatum(
            id: '1',
            question: 'How does matching work?',
            answer: 'Mutual likes create a match so you can chat.',
            status: '1',
          ),
        ],
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => HomeProvider()),
            ChangeNotifierProvider.value(value: profileProvider),
          ],
          child: const MaterialApp(home: FaqPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('How does matching work?'), findsOneWidget);
      await tester.tap(find.text('How does matching work?'));
      await tester.pumpAndSettle();
      expect(find.text('Mutual likes create a match so you can chat.'), findsOneWidget);
    });

    testWidgets('FaqPage renders error state with Retry button when faqError is set', (tester) async {
      final profileProvider = ProfileProvider()
        ..faqError = 'Unable to load FAQs right now.';

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => HomeProvider()),
            ChangeNotifierProvider.value(value: profileProvider),
          ],
          child: const MaterialApp(home: FaqPage()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Unable to load FAQs right now.'), findsOneWidget);
      expect(find.byKey(const Key('faq-retry')), findsOneWidget);
    });

    testWidgets('Loream legal page renders empty fallback and HTML content cleanly', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Loream(title: 'Privacy Policy', discription: ''),
        ),
      );
      expect(find.text('Privacy Policy'), findsOneWidget);
      expect(find.text('This page has no content yet.'), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: Loream(
            title: 'Terms of Service',
            discription: '<p>Welcome to LoveCloud terms.</p>',
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Terms of Service'), findsOneWidget);
      expect(
        find.textContaining('Welcome to LoveCloud terms.', findRichText: true),
        findsOneWidget,
      );
    });
  });
}
