import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lego_app/config/loja_config.dart';
import 'package:lego_app/data/database.dart';
import 'package:lego_app/data/repositories/drift_sets_repository.dart';
import 'package:lego_app/data/repositories/sets_repository.dart';
import 'package:lego_app/services/brickset_service.dart';
import 'package:lego_app/services/sync_service.dart';

const _camposDasRegras = {
  'nome', 'numeroSet', 'tema', 'pecas', 'idade', 'precoVenda', 'precoTabela',
  'estado', 'unidades', 'imagemUrl', 'descricaoLoja', 'ativo', 'ownerUid', 'updatedAt',
};

LegoSet _set({int quantidade = 1, bool paraVenda = true}) => LegoSet(
      numeroSet: 76920,
      tema: 'Speed Champions',
      descricao: 'Ford Mustang',
      valorSet: 27.99,
      valorComprado: 15,
      quantidade: quantidade,
      notas: 'privado',
      imagemUrl: 'https://exemplo.pt/a.jpg',
      pecas: 344,
      paraVenda: paraVenda,
      precoVenda: 24.9,
      idade: '9+',
      descricaoLoja: 'Caixa impecável',
    );

void main() {
  late AppDatabase db;
  late DriftSetsRepository repo;

  setUp(() {
    db = AppDatabase.comExecutor(NativeDatabase.memory());
    repo = DriftSetsRepository(db);
  });
  tearDown(() => db.close());

  Future<SetEntry> linha(int id) =>
      (db.select(db.setEntries)..where((t) => t.id.equals(id))).getSingle();

  test('os campos da loja sobrevivem a guardar e ler', () async {
    final id = await repo.add(_set().copyWith(estadoLoja: kEstadoUsadoCompleto));
    final lido = (await repo.getById(id))!;
    expect(lido.paraVenda, isTrue);
    expect(lido.precoVenda, 24.9);
    expect(lido.estadoLoja, kEstadoUsadoCompleto);
    expect(lido.idade, '9+');
    expect(lido.descricaoLoja, 'Caixa impecável');
  });

  test('a cópia pública só tem os campos aceites pelas regras', () async {
    final l = await linha(await repo.add(_set()));
    final dados = dadosParaLoja(l, 'Speed Champions', 'uid');
    expect(dados.keys.toSet(), _camposDasRegras);
    expect(dados['precoVenda'], 24.9);
    expect(dados['precoTabela'], 27.99);
    expect(dados['estado'], kEstadoNovoSelado);
    expect(dados['unidades'], 1);
  });

  test('só publica sets à venda, por vender, não apagados e com preço', () async {
    final l = await linha(await repo.add(_set()));
    expect(devePublicarNaLoja(l), isTrue);
    expect(devePublicarNaLoja(l.copyWith(quantidade: 0)), isTrue); // esgotado
    expect(devePublicarNaLoja(l.copyWith(paraVenda: false)), isFalse);
    expect(devePublicarNaLoja(l.copyWith(vendido: true)), isFalse);
    expect(devePublicarNaLoja(l.copyWith(deletado: true)), isFalse);
    expect(devePublicarNaLoja(l.copyWith(precoVenda: const Value(null))), isFalse);
    expect(devePublicarNaLoja(l.copyWith(precoVenda: const Value(0))), isFalse);
  });

  test('vender 1 de 3 baixa o stock e cria uma linha vendida', () async {
    final id = await repo.add(_set(quantidade: 3));
    final original = await linha(id);
    await repo.venderUmaUnidade(id, valorVenda: 22, dataVenda: DateTime(2026, 12, 1));

    final todas = await db.select(db.setEntries).get();
    expect(todas, hasLength(2));
    final stock = todas.firstWhere((l) => l.id == id);
    final vendida = todas.firstWhere((l) => l.id != id);
    expect(stock.quantidade, 2);
    expect(stock.uuid, original.uuid);
    expect(devePublicarNaLoja(stock), isTrue);
    expect(vendida.quantidade, 1);
    expect(vendida.vendido, isTrue);
    expect(vendida.valorVenda, 22);
    expect(vendida.uuid, isNotEmpty);
    expect(vendida.uuid, isNot(original.uuid));
    expect(devePublicarNaLoja(vendida), isFalse);
  });

  test('vender a última unidade marca a linha como vendida', () async {
    final id = await repo.add(_set());
    await repo.venderUmaUnidade(id, valorVenda: 22, dataVenda: DateTime(2026, 12, 1));
    final todas = await db.select(db.setEntries).get();
    expect(todas, hasLength(1));
    expect(todas.single.vendido, isTrue);
    expect(devePublicarNaLoja(todas.single), isFalse);
    expect(
      repo.venderUmaUnidade(id, valorVenda: 22, dataVenda: DateTime(2026)),
      throwsStateError,
    );
  });

  test('republicar volta a pôr pendentes só os sets à venda', () async {
    final aVenda = await repo.add(_set());
    final outro = await repo.add(_set(paraVenda: false));
    final antigo = DateTime(2026, 1, 1);
    for (final id in [aVenda, outro]) {
      await (db.update(db.setEntries)..where((t) => t.id.equals(id)))
          .write(SetEntriesCompanion(updatedAt: Value(antigo)));
      await db.marcarComoSincronizado(id, antigo, ownerUid: 'uid');
    }
    expect(await db.linhasPendentesEnvio('uid'), isEmpty);
    expect(await repo.republicarNaLoja(), 1);
    expect((await db.linhasPendentesEnvio('uid')).map((l) => l.id), [aVenda]);
  });

  test('a migração 4 -> 5 mantém os dados', () async {
    final antiga = AppDatabase.comExecutor(NativeDatabase.memory(setup: (raw) {
      // Esquema da versão 4, tal como estava antes dos campos da loja.
      raw.execute('CREATE TABLE temas (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          'nome TEXT NOT NULL UNIQUE)');
      raw.execute('CREATE TABLE set_entries (id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT, '
          'numero_set INTEGER NOT NULL, tema_id INTEGER NOT NULL REFERENCES temas (id), '
          'descricao TEXT NOT NULL, ano INTEGER NULL, valor_set REAL NOT NULL, '
          'valor_comprado REAL NOT NULL, data_compra INTEGER NULL, '
          'quantidade INTEGER NOT NULL DEFAULT 1, vendido INTEGER NOT NULL DEFAULT 0, '
          'valor_venda REAL NULL, data_venda INTEGER NULL, notas TEXT NULL, '
          "imagem_url TEXT NULL, pecas INTEGER NULL, uuid TEXT NOT NULL DEFAULT '', "
          'updated_at INTEGER NULL, synced_at INTEGER NULL, '
          'deletado INTEGER NOT NULL DEFAULT 0, owner_uid TEXT NULL)');
      raw.execute("INSERT INTO temas (nome) VALUES ('City')");
      raw.execute('INSERT INTO set_entries (numero_set, tema_id, descricao, valor_set, '
          "valor_comprado, quantidade, notas, uuid) VALUES (60000, 1, 'Moto', 10, 8, 2, 'n', 'u1')");
      raw.execute('PRAGMA user_version = 4');
    }));
    addTearDown(antiga.close);

    final s = (await DriftSetsRepository(antiga).watchAll().first).single;
    expect(s.numeroSet, 60000);
    expect(s.tema, 'City');
    expect(s.quantidade, 2);
    expect(s.notas, 'n');
    expect(s.uuid, 'u1');
    expect(s.paraVenda, isFalse);
    expect(s.precoVenda, isNull);
  });

  test('idade sugerida a partir do Brickset', () {
    expect(BricksetSet.fromJson({'ageRange': {'min': 9}}).idadeSugerida, '9+');
    expect(BricksetSet.fromJson({}).idadeSugerida, isNull);
  });
}
