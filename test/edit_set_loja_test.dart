import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lego_app/config/loja_config.dart';
import 'package:lego_app/data/auth_providers.dart';
import 'package:lego_app/data/database.dart';
import 'package:lego_app/data/providers.dart';
import 'package:lego_app/data/repositories/drift_sets_repository.dart';
import 'package:lego_app/data/repositories/sets_repository.dart';
import 'package:lego_app/l10n/generated/app_localizations.dart';
import 'package:lego_app/ui/features/lista/edit_set_screen_new.dart';

const _set = LegoSet(
  numeroSet: 76920,
  tema: 'City',
  descricao: 'Mustang',
  valorSet: 27.99,
  valorComprado: 15,
  quantidade: 2,
);

void main() {
  late AppDatabase db;
  late DriftSetsRepository repo;

  Future<LegoSet> abrir(WidgetTester tester, {required bool dono}) async {
    // Sem rede: guardar não deve tentar falar com o Firestore.
    final msgs = tester.binding.defaultBinaryMessenger;
    msgs.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['none']);
    msgs.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity_status'), (_) async => null);

    db = AppDatabase.comExecutor(NativeDatabase.memory());
    repo = DriftSetsRepository(db);
    addTearDown(db.close);
    final set = (await tester.runAsync(() async => repo.getById(await repo.add(_set))))!;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        setsRepositoryProvider.overrideWithValue(repo),
        temasProvider.overrideWith((ref) => Stream.value(['City'])),
        utilizadorAtualProvider.overrideWith((ref) => Stream.value(null)),
        donoDaLojaProvider.overrideWithValue(dono),
      ],
      child: MaterialApp(
        locale: const Locale('pt'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => EditSetScreenNew(set: set))),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    return set;
  }

  Future<void> tocar(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('quem não é o dono não vê a secção da loja', (tester) async {
    await abrir(tester, dono: false);
    expect(find.text('Loja Bricks4You', skipOffstage: false), findsNothing);
  });

  testWidgets('pôr à venda valida e guarda o preço', (tester) async {
    final set = await abrir(tester, dono: true);
    await tocar(tester, find.text('Pôr à venda na loja', skipOffstage: false));

    final preco = find.widgetWithText(TextFormField, 'Preço de venda (€)', skipOffstage: false);
    expect(tester.widget<TextFormField>(preco).controller!.text, '27.99');

    final guardar = find.byIcon(Icons.save, skipOffstage: false);
    await tester.enterText(preco, '0');
    await tocar(tester, guardar);
    expect(find.byType(EditSetScreenNew), findsOneWidget);

    await tester.enterText(preco, '24,90');
    await tocar(tester, guardar);
    expect(find.byType(EditSetScreenNew), findsNothing);

    final lido = (await tester.runAsync(() => repo.getById(set.id!)))!;
    expect(lido.paraVenda, isTrue);
    expect(lido.precoVenda, 24.9);
    expect(lido.estadoLoja, kEstadoNovoSelado);
  });

  testWidgets('vender 1 unidade pede o preço e baixa o stock', (tester) async {
    final set = await abrir(tester, dono: true);
    await tocar(tester, find.text('Vender 1 unidade', skipOffstage: false));
    await tester.tap(find.widgetWithText(FilledButton, 'Vender'));
    await tester.pumpAndSettle();
    expect(find.byType(EditSetScreenNew), findsNothing);

    final lido = (await tester.runAsync(() => repo.getById(set.id!)))!;
    expect(lido.quantidade, 1);
    expect(lido.vendido, isFalse);
  });
}
