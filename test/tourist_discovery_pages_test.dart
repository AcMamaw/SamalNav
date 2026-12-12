import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:samal_nav/models/destination_record.dart';
import 'package:samal_nav/models/dsh_local_notification.dart';
import 'package:samal_nav/screens/tourist_screens/favorite_page.dart';
import 'package:samal_nav/screens/tourist_screens/home_page.dart';
import 'package:samal_nav/screens/tourist_screens/map_page.dart';
import 'package:samal_nav/services/tourist_favorites_repository.dart';
import 'package:samal_nav/services/local_itinerary_draft_store.dart';

const _destinationId = '20000000-0000-4000-8000-000000000001';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'Home displays injected destination records across supported widths',
    (tester) async {
      final repository = _FakeFavoritesRepository();
      for (final width in [360.0, 390.0, 768.0, 1280.0, 1440.0]) {
        await tester.binding.setSurfaceSize(Size(width, 900));
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: HomePage(
                destinationLoader: () async => [_destination()],
                favoritesRepository: repository,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Evidence Cove'),
          findsWidgets,
          reason: 'width=$width',
        );
        expect(
          find.text('Isla Reta Beach'),
          findsNothing,
          reason: 'sample catalogue must not appear',
        );
        expect(tester.takeException(), isNull, reason: 'width=$width');
      }
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets(
    'Home shows only explicitly labelled fallback records as unqualified',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              destinationLoader: () async => [
                _destination(
                  source: DestinationRecordSource.fallback,
                  id: 'fallback-1',
                ),
              ],
              favoritesRepository: _FakeFavoritesRepository(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('OFFLINE LISTING - NOT VERIFIED'), findsWidgets);
      expect(find.text('Evidence Cove'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets(
    'Favorites loads UUID-backed records and removes by destination UUID',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 900));
      final repository = _FakeFavoritesRepository()..favorites = [_favorite()];
      await tester.pumpWidget(
        MaterialApp(
          home: FavoritePage(
            repository: repository,
            destinationLoader: () async => [_destination()],
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Evidence Cove'), findsOneWidget);
      expect(find.text('Recently Viewed'), findsNothing);
      expect(find.text('Avg Rating'), findsNothing);
      await tester.tap(find.byTooltip('Remove Evidence Cove from Favorites'));
      await tester.pumpAndSettle();
      expect(repository.removedIds, [_destinationId]);
      await tester.binding.setSurfaceSize(null);
    },
  );

  testWidgets('Home search returns only matching destination records', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            destinationLoader: () async => [
              _destination(),
              _destination(
                id: '20000000-0000-4000-8000-000000000002',
                name: 'Hidden Cove',
              ),
            ],
            favoritesRepository: _FakeFavoritesRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Hidden Cove');
    await tester.pumpAndSettle();
    expect(find.text('Hidden Cove'), findsNWidgets(2));
    expect(find.text('Evidence Cove'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Home detail panel uses the selected record description', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 900));
    await tester.pumpWidget(
      MaterialApp(
        routes: {
          '/plan': (_) => const Scaffold(body: Text('Existing Plan page')),
        },
        home: Scaffold(
          body: HomePage(
            destinationLoader: () async => [_destination()],
            favoritesRepository: _FakeFavoritesRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final destination = find.text('Evidence Cove').first;
    await tester.ensureVisible(destination);
    await tester.tap(destination);
    await tester.pumpAndSettle();
    expect(find.text('A synthetic widget-test fixture.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    final addToPlan = find.text('Add to Plan');
    await tester.ensureVisible(addToPlan);
    await tester.tap(addToPlan);
    await tester.pumpAndSettle();
    expect(find.text('Existing Plan page'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Favorites does not load or mutate account data for a guest', (
    tester,
  ) async {
    final repository = _FakeFavoritesRepository(userId: null)
      ..favorites = [_favorite()];
    await tester.pumpWidget(
      MaterialApp(
        home: FavoritePage(
          repository: repository,
          destinationLoader: () async => [_destination()],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Sign in to view account Favorites.'), findsOneWidget);
    expect(find.text('Evidence Cove'), findsNothing);
    expect(repository.removedIds, isEmpty);
  });

  testWidgets('Home reports destination loading failure truthfully', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomePage(
            destinationLoader: () async => throw StateError('offline'),
            favoritesRepository: _FakeFavoritesRepository(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Destinations are unavailable.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Home shows only persisted DSH notifications and marks them read',
    (tester) async {
      final setup = (await tester.runAsync(() async {
        final directory = await Directory.systemTemp.createTemp(
          'samal-home-dsh-notifications-',
        );
        Hive.init(directory.path);
        final box = await Hive.openBox<String>(
          LocalItineraryDraftStore.boxName,
        );
        final store = LocalItineraryDraftStore(
          box: box,
          ownerId: 'home-notification-tourist',
        );
        return (directory: directory, box: box, store: store);
      }))!;
      final directory = setup.directory;
      final box = setup.box;
      final store = setup.store;
      const kind = DshLocalNotificationKind.reassessment;
      const itineraryId = 'notification-trip';
      const revision = 'revision-1';
      const disruptionId = 'delay-leg-1';
      final notice = DshLocalNotification(
        id: DshLocalNotification.stableId(
          accountId: 'home-notification-tourist',
          itineraryId: itineraryId,
          itineraryRevision: revision,
          disruptionId: disruptionId,
          disruptionVersion: 1,
          kind: kind,
        ),
        accountId: 'home-notification-tourist',
        itineraryId: itineraryId,
        itineraryRevision: revision,
        disruptionId: disruptionId,
        disruptionVersion: 1,
        evidenceFingerprint: 'synthetic-evidence-fingerprint',
        kind: kind,
        title: 'Delay reassessment completed',
        message:
            'A reported delay was assessed using the accepted route timing.',
        source: 'Synthetic tourist report fixture',
        createdAt: DateTime.utc(2026, 12, 12),
      );
      await tester.runAsync(() => store.saveDshNotification(notice));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomePage(
              destinationLoader: () async => const [],
              favoritesRepository: _FakeFavoritesRepository(),
              localDraftStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('show_local_notifications')));
      await tester.pumpAndSettle();
      expect(find.text('On-device notifications'), findsOneWidget);
      expect(find.text('Delay reassessment completed'), findsOneWidget);
      expect(
        find.textContaining(
          'Background checks and push delivery are unavailable.',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Synthetic tourist report fixture'),
        findsOneWidget,
      );

      await tester.runAsync(() => store.markDshNotificationRead(notice.id));
      expect(store.readDshNotifications().single.isRead, isTrue);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(() async {
        await box.close();
        await Hive.close();
        await directory.delete(recursive: true);
      });
    },
  );

  testWidgets('Favorites empty state does not invent saved destinations', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: FavoritePage(
          repository: _FakeFavoritesRepository(),
          destinationLoader: () async => const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No saved destinations yet.'), findsOneWidget);
    expect(find.text('Recently Viewed'), findsNothing);
  });
  testWidgets('Map reports location permission failures without a fix', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    await tester.pumpWidget(
      MaterialApp(
        home: MapPage(
          showMapTiles: false,
          destinationLoader: () async => [_destination()],
          locationLoader: () async => throw StateError('permission denied'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.text('Location permission or service is unavailable.'),
      findsOneWidget,
    );
    await tester.binding.setSurfaceSize(null);
  });
  testWidgets('Map does not request device location until the tourist asks', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    var locationCalls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MapPage(
          showMapTiles: false,
          destinationLoader: () async => [_destination()],
          locationLoader: () async {
            locationCalls += 1;
            return null;
          },
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(locationCalls, 0);
    expect(find.text('Evidence Cove'), findsWidgets);
    await tester.tap(find.byIcon(Icons.my_location_rounded));
    await tester.pump();
    await tester.pump();
    expect(locationCalls, 1);
    expect(find.text('Current location is unavailable.'), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
  });

  test('MapPlace preserves destination UUID and supplied coordinates', () {
    final place = MapPlace.fromRecord(_destination());
    expect(place.destinationId, _destinationId);
    expect(place.coords.latitude, 7.1);
    expect(place.coords.longitude, 125.7);
  });
}

DestinationRecord _destination({
  DestinationRecordSource source = DestinationRecordSource.database,
  String id = _destinationId,
  String name = 'Evidence Cove',
}) => DestinationRecord(
  id: id,
  name: name,
  location: 'Samal Island',
  lat: 7.1,
  lng: 125.7,
  category: 'Beach',
  rating: null,
  status: 'active',
  isVerified: false,
  description: 'A synthetic widget-test fixture.',
  source: source,
  hasUsableCoordinates: true,
);

TouristFavorite _favorite() => const TouristFavorite(
  rowId: '30000000-0000-4000-8000-000000000001',
  destinationId: _destinationId,
  name: 'Evidence Cove',
  location: 'Samal Island',
  category: 'Beach',
);

class _FakeFavoritesRepository implements TouristFavoritesRepository {
  List<TouristFavorite> favorites = [];
  final removedIds = <String>[];
  final addedIds = <String>[];

  _FakeFavoritesRepository({
    this.userId = '10000000-0000-4000-8000-000000000001',
  });

  final String? userId;

  @override
  String? get authenticatedUserId => userId;

  @override
  Future<List<TouristFavorite>> fetchCurrentUserFavorites() async => favorites;

  @override
  Future<void> add(DestinationRecord destination) async =>
      addedIds.add(destination.id);

  @override
  Future<void> remove(String destinationId) async =>
      removedIds.add(destinationId);
}
