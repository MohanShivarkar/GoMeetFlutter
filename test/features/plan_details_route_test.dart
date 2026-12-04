import 'package:dating/Logic/cubits/Home_cubit/home_cubit.dart';
import 'package:dating/Logic/cubits/Home_cubit/homestate.dart';
import 'package:dating/core/routes.dart';
import 'package:dating/core/ui.dart';
import 'package:dating/data/models/homemodel.dart';
import 'package:dating/presentation/screens/BottomNavBar/homeProvider/homeprovier.dart';
import 'package:dating/presentation/screens/other/premium/plandetials.dart';
import 'package:dating/presentation/widgets/other_widget.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _TestHomeCubit extends HomePageCubit {
  _TestHomeCubit(HomePageStates initial) {
    emit(initial);
  }
}

void main() {
  test('Routes.onGenerateRoute resolves PlanDetils.planRoutes (/planDetils)', () {
    final route = Routes.onGenerateRoute(
      const RouteSettings(name: PlanDetils.planRoutes),
    );
    expect(route, isNotNull);
  });

  testWidgets('Active subscriber can navigate to /planDetils and navigate back',
      (tester) async {
    final homeModel = HomeModel(
      planId: '2',
      currency: '\$',
      plandata: Plandata(
        planTitle: 'Gold Monthly',
        planDescription: 'Unlimited likes and direct chat',
        pName: 'Razorpay',
        transId: 'TXN-998877',
        planStartDate: '2026-12-01 00:00:00',
        planEndDate: '2027-01-01 00:00:00',
        amount: '499',
      ),
    );
    final homeCubit = _TestHomeCubit(HomeCompleteState(homeModel));
    final homeProvider = HomeProvider()..currency = '\$';

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeProvider>.value(value: homeProvider),
          BlocProvider<HomePageCubit>.value(value: homeCubit),
        ],
        child: MaterialApp(
          theme: Themes.defaultTheme,
          onGenerateRoute: Routes.onGenerateRoute,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pushNamed(context, PlanDetils.planRoutes);
                  },
                  child: const Text('Open Active Plan'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    // Navigate from profile-like screen into /planDetils
    await tester.tap(find.text('Open Active Plan'));
    await tester.pumpAndSettle();

    expect(find.byType(PlanDetils), findsOneWidget);
    expect(find.text('Gold Monthly'), findsOneWidget);
    expect(find.text('Unlimited likes and direct chat'), findsOneWidget);
    expect(find.text('Razorpay'), findsOneWidget);
    expect(find.text('TXN-998877'), findsOneWidget);
    expect(find.text('\$499'), findsOneWidget);

    // Back navigation returns cleanly to the origin screen
    await tester.tap(find.byType(BackButtons));
    await tester.pumpAndSettle();

    expect(find.byType(PlanDetils), findsNothing);
    expect(find.text('Open Active Plan'), findsOneWidget);
  });

  testWidgets('PlanDetils handles null plandata gracefully without throwing',
      (tester) async {
    final homeCubit = _TestHomeCubit(HomeCompleteState(HomeModel(planId: '1')));
    final homeProvider = HomeProvider();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<HomeProvider>.value(value: homeProvider),
          BlocProvider<HomePageCubit>.value(value: homeCubit),
        ],
        child: MaterialApp(
          theme: Themes.defaultTheme,
          home: const PlanDetils(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No active membership details available.'), findsOneWidget);
  });
}
