import '../database.dart';

/// Modelo de domínio simples (não depende do código gerado pelo Drift),
/// para a UI e os providers não terem de conhecer a camada de BD.
class LegoSet {
  final int? id;
  final int numeroSet;
  final String tema;
  final String descricao;
  final int? ano;
  final double valorSet;
  final double valorComprado;
  final DateTime? dataCompra;
  final int quantidade;
  final bool vendido;
  final double? valorVenda;
  final DateTime? dataVenda;
  final String? notas;
  final String? imagemUrl; // preenchido automaticamente a partir do Brickset
  final int? pecas; // número de peças, também vindo do Brickset

  // ---- Loja Bricks4You ----
  final bool paraVenda;
  final double? precoVenda; // preço pedido na loja (≠ valorVenda, o preço a que foi vendido)
  final String? estadoLoja; // ver kEstadosLoja
  final String? idade; // "9+", "18+"
  final String? descricaoLoja;

  // ---- Campos de sincronização com o Firestore ----
  // Não precisas de os preencher ao criar/editar um set no formulário —
  // o DriftSetsRepository trata deles sozinho (gera uuid, marca
  // updatedAt, etc). Só interessam ao SyncService.
  final String? uuid; // identificador estável, igual em todos os dispositivos
  final DateTime? updatedAt; // última alteração local
  final DateTime? syncedAt; // última vez que esta versão foi confirmada no Firestore
  final bool deletado; // apagado localmente mas ainda não confirmado no Firestore
  final String? ownerUid; // uid do Firebase dono deste set

  const LegoSet({
    this.id,
    required this.numeroSet,
    required this.tema,
    required this.descricao,
    this.ano,
    required this.valorSet,
    required this.valorComprado,
    this.dataCompra,
    this.quantidade = 1,
    this.vendido = false,
    this.valorVenda,
    this.dataVenda,
    this.notas,
    this.imagemUrl,
    this.pecas,
    this.paraVenda = false,
    this.precoVenda,
    this.estadoLoja,
    this.idade,
    this.descricaoLoja,
    this.uuid,
    this.updatedAt,
    this.syncedAt,
    this.deletado = false,
    this.ownerUid,
  });

  /// Desconto % sobre o valor de tabela. Calculado, nunca guardado.
  double get descontoPercent {
    if (valorSet <= 0) return 0;
    return (1 - (valorComprado / valorSet)) * 100;
  }

  /// Margem de venda (%) sobre o valor comprado. Só faz sentido se vendido.
  double? get margemVendaPercent {
    if (!vendido || valorVenda == null || valorComprado <= 0) return null;
    return ((valorVenda! - valorComprado) / valorComprado) * 100;
  }

  /// Cópia com alguns campos substituídos. Um argumento omitido (ou null)
  /// mantém o valor atual — não serve para limpar um campo opcional.
  LegoSet copyWith({
    int? id,
    int? numeroSet,
    String? tema,
    String? descricao,
    int? ano,
    double? valorSet,
    double? valorComprado,
    DateTime? dataCompra,
    int? quantidade,
    bool? vendido,
    double? valorVenda,
    DateTime? dataVenda,
    String? notas,
    String? imagemUrl,
    int? pecas,
    bool? paraVenda,
    double? precoVenda,
    String? estadoLoja,
    String? idade,
    String? descricaoLoja,
    String? uuid,
    DateTime? updatedAt,
    DateTime? syncedAt,
    bool? deletado,
    String? ownerUid,
  }) => LegoSet(
    id: id ?? this.id,
    numeroSet: numeroSet ?? this.numeroSet,
    tema: tema ?? this.tema,
    descricao: descricao ?? this.descricao,
    ano: ano ?? this.ano,
    valorSet: valorSet ?? this.valorSet,
    valorComprado: valorComprado ?? this.valorComprado,
    dataCompra: dataCompra ?? this.dataCompra,
    quantidade: quantidade ?? this.quantidade,
    vendido: vendido ?? this.vendido,
    valorVenda: valorVenda ?? this.valorVenda,
    dataVenda: dataVenda ?? this.dataVenda,
    notas: notas ?? this.notas,
    imagemUrl: imagemUrl ?? this.imagemUrl,
    pecas: pecas ?? this.pecas,
    paraVenda: paraVenda ?? this.paraVenda,
    precoVenda: precoVenda ?? this.precoVenda,
    estadoLoja: estadoLoja ?? this.estadoLoja,
    idade: idade ?? this.idade,
    descricaoLoja: descricaoLoja ?? this.descricaoLoja,
    uuid: uuid ?? this.uuid,
    updatedAt: updatedAt ?? this.updatedAt,
    syncedAt: syncedAt ?? this.syncedAt,
    deletado: deletado ?? this.deletado,
    ownerUid: ownerUid ?? this.ownerUid,
  );

  /// Cópia com o [id] substituído — usado quando descobrimos que um set
  /// vindo de fora (ex: import) corresponde a um registo já existente.
  LegoSet withId(int novoId) => copyWith(id: novoId);
}

/// Contrato que a UI e os providers usam. Hoje tem uma única implementação
/// (DriftSetsRepository); no futuro pode ganhar uma FirebaseSetsRepository
/// ou uma versão híbrida com sincronização, sem alterar quem a consome.
abstract class SetsRepository {
  // ---- CRUD básico ----
  Stream<List<LegoSet>> watchAll();
  Future<LegoSet?> getById(int id);
  Future<int> add(LegoSet set);
  Future<void> update(LegoSet set);
  Future<void> delete(int id);

  // ---- Loja Bricks4You ----
  /// Regista a venda de UMA unidade do set [id]. Se houver mais unidades,
  /// baixa a quantidade e cria uma linha nova, já vendida, para esta; se
  /// for a última, marca a própria linha como vendida.
  Future<void> venderUmaUnidade(int id, {required double valorVenda, required DateTime dataVenda});

  /// Marca todos os sets à venda para serem publicados de novo no próximo
  /// sync. Devolve quantos foram marcados.
  Future<int> republicarNaLoja();

  // ---- Temas ----
  Stream<List<String>> watchTemas();
  Future<void> addTema(String nome);

  /// Para o ecrã "Gerir temas" (Definições): todos os temas com a
  /// contagem de sets de cada um (0 incluído).
  Stream<List<TemaComContagem>> watchTemasComContagem();

  /// Apaga um tema — só é apagado de facto se não tiver nenhum set
  /// associado. Devolve `false` se afinal já não estava vazio.
  Future<bool> apagarTema(int temaId);

  // ---- Dashboard: totais ----
  Stream<double> watchTotalCompras();
  Stream<double> watchTotalVendas();
  Stream<double> watchTotalValorSet();
  Stream<List<TotalPorAno>> watchComprasPorAno();
  Stream<List<TotalPorAno>> watchVendasPorAno();
  Stream<List<TotalPorTema>> watchComprasPorTema();
  Stream<List<TemaResumo>> watchContagemPorTema();
  Stream<List<AnoCompraResumo>> watchResumoComprasPorAno();

  // ---- Dashboard: comparação de períodos ----
  Future<double> totalComprasEntre(DateTime inicio, DateTime fimExclusivo);
  Future<double> totalVendasEntre(DateTime inicio, DateTime fimExclusivo);

  //-- Profile
  Stream<double> watchTotalSets();
  Stream<double> watchTotalPecas();


  // ---- Import / export ----
  /// Insere em bloco (usado pelo import do xlsx). Uma linha que já exista
  /// (mesmo número de set + mesma data de compra) não é duplicada — todos
  /// os restantes campos (valor pago, quantidade, vendido, valor de venda,
  /// etc.) são atualizados com os valores do ficheiro importado.
  Future<ImportResult> addAll(List<LegoSet> sets);
}

/// Resultado de uma importação em bloco.
class ImportResult {
  final int inseridos;
  final int atualizados;

  const ImportResult({required this.inseridos, required this.atualizados});
}