import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../config/loja_config.dart';
import '../../../data/auth_providers.dart';
import '../../../data/brickset_settings.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/sets_repository.dart';
import '../../../data/sync_providers.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../services/brickset_service.dart';
import '../settings/brickset_api_key_dialog.dart';
import '../settings/brickset_search_sheet.dart';

/// Ecrã de formulário. Se [set] for null, cria um set novo; caso
/// contrário, edita o set passado (usa o mesmo ecrã para os dois casos).
///
/// [initialBricksetSet] permite abrir o formulário JÁ pré-preenchido a
/// partir de um resultado do Brickset (ex: vindo do scanner de código de
/// barras) — só é considerado quando [set] é null (criação). Se ambos
/// forem passados, [set] tem prioridade (estamos a editar um set real).
class EditSetScreenNew extends ConsumerStatefulWidget {
  final LegoSet? set;
  final BricksetSet? initialBricksetSet;
  const EditSetScreenNew({super.key, this.set, this.initialBricksetSet});

  @override
  ConsumerState<EditSetScreenNew> createState() => _EditSetScreenStateNew();
}

class _EditSetScreenStateNew extends ConsumerState<EditSetScreenNew> {
  final _formKey = GlobalKey<FormState>();
  final _dateFormat = DateFormat('dd/MM/yyyy');

  late final TextEditingController _numeroSetCtrl;
  late final TextEditingController _descricaoCtrl;
  late final TextEditingController _anoCtrl;
  late final TextEditingController _valorSetCtrl;
  late final TextEditingController _valorCompradoCtrl;
  late final TextEditingController _quantidadeCtrl;
  late final TextEditingController _valorVendaCtrl;
  late final TextEditingController _notasCtrl;
  late final TextEditingController _pecasCtrl;
  late final TextEditingController _precoVendaCtrl;
  late final TextEditingController _idadeCtrl;
  late final TextEditingController _descricaoLojaCtrl;

  String? _temaSelecionado;
  DateTime? _dataCompra;
  DateTime? _dataVenda;
  bool _vendido = false;
  bool _paraVenda = false;
  String? _estadoLoja;
  bool _aGuardar = false;
  String? _imagemUrl;
  bool _aPesquisarBrickset = false;

  bool get _aEditar => widget.set != null;

  @override
  void initState() {
    super.initState();
    final s = widget.set;
    _numeroSetCtrl = TextEditingController(text: s?.numeroSet.toString() ?? '');
    _descricaoCtrl = TextEditingController(text: s?.descricao ?? '');
    _anoCtrl = TextEditingController(text: s?.ano?.toString() ?? '');
    _valorSetCtrl = TextEditingController(text: s?.valorSet.toString() ?? '');
    _valorCompradoCtrl = TextEditingController(text: s?.valorComprado.toString() ?? '');
    _quantidadeCtrl = TextEditingController(text: (s?.quantidade ?? 1).toString());
    _valorVendaCtrl = TextEditingController(text: s?.valorVenda?.toString() ?? '');
    _notasCtrl = TextEditingController(text: s?.notas ?? '');
    _pecasCtrl = TextEditingController(text: s?.pecas?.toString() ?? '');
    _precoVendaCtrl = TextEditingController(text: s?.precoVenda?.toString() ?? '');
    _idadeCtrl = TextEditingController(text: s?.idade ?? '');
    _descricaoLojaCtrl = TextEditingController(text: s?.descricaoLoja ?? '');
    _paraVenda = s?.paraVenda ?? false;
    _estadoLoja = s?.estadoLoja;
    _temaSelecionado = s?.tema;
    _dataCompra = s?.dataCompra;
    _dataVenda = s?.dataVenda;
    _vendido = s?.vendido ?? false;
    _imagemUrl = s?.imagemUrl;

    // Vindo do scanner: pré-preenche com os dados do Brickset. Só entra
    // aqui na criação (widget.set == null) — se estivermos a editar um
    // set já existente, os dados reais desse set têm sempre prioridade.
    final bs = widget.initialBricksetSet;
    if (!_aEditar && bs != null) {
      _numeroSetCtrl.text = bs.number;
      _descricaoCtrl.text = bs.descricaoSugerida;
      if (bs.year != null) _anoCtrl.text = '${bs.year}';
      if (bs.pieces != null) _pecasCtrl.text = '${bs.pieces}';
      _idadeCtrl.text = bs.idadeSugerida ?? '';
      _imagemUrl = bs.imageUrl ?? bs.thumbnailUrl;
      _temaSelecionado = bs.theme;
      if (bs.precoSugeridoEUR != null) {
        _valorSetCtrl.text = '${bs.precoSugeridoEUR}';
      }
    }
  }

  @override
  void dispose() {
    _numeroSetCtrl.dispose();
    _descricaoCtrl.dispose();
    _anoCtrl.dispose();
    _valorSetCtrl.dispose();
    _valorCompradoCtrl.dispose();
    _quantidadeCtrl.dispose();
    _valorVendaCtrl.dispose();
    _notasCtrl.dispose();
    _pecasCtrl.dispose();
    _precoVendaCtrl.dispose();
    _idadeCtrl.dispose();
    _descricaoLojaCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final temasAsync = ref.watch(temasProvider);
    final t = AppLocalizations.of(context)!;

    return PopScope(
        canPop: false, // Bloqueia o pop automático para podermos validar primeiro
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;

          final querSair = await _confirmarSair();
          if (querSair && context.mounted) {
            Navigator.of(context).pop();
          }
        },
        child:Scaffold(
          appBar: AppBar(
            title: Text(_aEditar ? t.setEditTitle : t.setNewTitle),
            actions: [
              if (_aEditar)
                IconButton(
                  tooltip: t.mysetsScreenDialogDeleteTitle,
                  icon: const Icon(Icons.delete_outline),
                  color: Theme.of(context).colorScheme.error,
                  onPressed: _aGuardar ? null : _confirmarEApagar,
                ),
              IconButton(
                tooltip: t.apiKeyDialogTitle,
                icon: const Icon(Icons.settings_outlined),
                onPressed: () => showBricksetApiKeyDialog(context, ref),
              ),
            ],
          ),
          body: Form(
            key: _formKey,
            child: ListView(
              // Mantém todos os campos montados: o Form só valida os que existem,
              // e um ListView desmonta os que saem do ecrã.
              scrollCacheExtent: const ScrollCacheExtent.pixels(5000),
              padding: const EdgeInsets.all(16),
              children: [
                if (_imagemUrl != null) ...[
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(
                        _imagemUrl!,
                        height: 160,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(
                          height: 160,
                          child: Center(child: Icon(Icons.image_not_supported, size: 48)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _numeroSetCtrl,
                  decoration: InputDecoration(
                    labelText: t.setNumberLabel,
                    helperText: t.setNumberHelper,
                    suffixIcon: _aPesquisarBrickset
                        ? const Padding(
                        padding: EdgeInsets.all(12),
                        child: SizedBox(
                            width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)))
                        : IconButton(
                      icon: const Icon(Icons.search),
                      tooltip: t.setNumberTooltip,
                      onPressed: _pesquisarBrickset,
                    ),
                  ),
                  keyboardType: TextInputType.number,
                  validator: (v) => (v == null || int.tryParse(v) == null) ? t.setNumberInvalid : null,
                ),
                const SizedBox(height: 12),

                temasAsync.when(
                  data: (temas) => _temaField(temas),
                  loading: () => const LinearProgressIndicator(),
                  error: (e, _) => Text(t.setErrorLoadTheme(e)),
                ),
                const SizedBox(height: 12),

                TextFormField(
                  controller: _descricaoCtrl,
                  decoration:  InputDecoration(labelText: t.setDescricaoLabel),
                  validator: (v) => (v == null || v.trim().isEmpty) ? t.setInvalidError : null,
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _anoCtrl,
                        decoration: InputDecoration(labelText: t.setAnoLancamentoLabel),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _pecasCtrl,
                        decoration: InputDecoration(labelText: t.setNumeroPecasLabel),
                        keyboardType: TextInputType.number,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _valorSetCtrl,
                        decoration:  InputDecoration(labelText: t.setValorTabelaLabel),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) => (v == null || double.tryParse(v) == null) ? t.setInvalidError : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _valorCompradoCtrl,
                        decoration: InputDecoration(labelText: t.setValorPagoLabel),
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        validator: (v) => (v == null || double.tryParse(v) == null) ? t.setInvalidError : null,
                      ),
                    ),
                  ],
                ),

                // Exibir os dois cards apenas em modo de edição
                if (_aEditar) ...[
                  const SizedBox(height: 12),
                  _buildCardsDiferenca(),
                ],

                const SizedBox(height: 12),

                TextFormField(
                  controller: _quantidadeCtrl,
                  decoration: InputDecoration(labelText: t.setQuantidadeLabel),
                  keyboardType: TextInputType.number,
                  validator: (v) => (v == null || int.tryParse(v) == null) ? t.setInvalidError : null,
                ),
                const SizedBox(height: 12),

                _dataField(
                  label: t.setDataCompraLabel,
                  valor: _dataCompra,
                  onEscolher: (d) => setState(() => _dataCompra = d),
                ),
                const SizedBox(height: 12),

                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title:  Text(t.setVendidoLabel),
                  value: _vendido,
                  onChanged: (v) => setState(() => _vendido = v),
                ),

                if (_vendido) ...[
                  TextFormField(
                    controller: _valorVendaCtrl,
                    decoration: InputDecoration(labelText: t.setValorVendaLabel),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    validator: (v) {
                      if (!_vendido) return null;
                      return (v == null || double.tryParse(v) == null) ? t.setInvalidError : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  _dataField(
                    label: t.setDataVendaLabel,
                    valor: _dataVenda,
                    onEscolher: (d) => setState(() => _dataVenda = d),
                  ),
                  const SizedBox(height: 12),
                ],

                TextFormField(
                  controller: _notasCtrl,
                  decoration: InputDecoration(labelText: t.setNotasLabel),
                  maxLines: 2,
                ),
                if (ref.watch(donoDaLojaProvider)) ..._secaoLoja(),
                const SizedBox(height: 24),

                FilledButton.icon(
                  onPressed: _aGuardar ? null : _guardar,
                  icon: _aGuardar
                      ? const SizedBox(
                      width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.save),
                  label: Text(_aEditar ? t.setbtnEditar : t.setbtnGuardar),
                ),
                if (_aEditar) ...[
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _aGuardar ? null : _confirmarEApagar,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      side: BorderSide(color: Theme.of(context).colorScheme.error),
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(t.commonDelete),
                  ),
                ],
              ],
            ),
          ),
        ));
  }

  /// Aceita vírgula ou ponto como separador decimal ("24,90" / "24.90").
  double? _lerPreco(String? texto) =>
      double.tryParse((texto ?? '').trim().replaceAll(',', '.'));

  String? _validarPreco(String? texto) {
    final valor = _lerPreco(texto);
    return valor == null || !valor.isFinite || valor <= 0
        ? AppLocalizations.of(context)!.lojaPrecoInvalido
        : null;
  }

  /// Secção "Loja Bricks4You" — só para o dono da loja.
  List<Widget> _secaoLoja() {
    final t = AppLocalizations.of(context)!;
    final ligado = _paraVenda && !_vendido;
    final s = widget.set;

    return [
      const SizedBox(height: 24),
      Text(t.lojaSectionTitle, style: Theme.of(context).textTheme.titleMedium),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(t.lojaParaVendaLabel),
        subtitle: Text(_vendido
            ? t.lojaVendidoHelper
            : t.lojaParaVendaHelper(Uri.parse(kLojaUrl).host)),
        value: ligado,
        onChanged: _vendido
            ? null
            : (v) => setState(() {
          _paraVenda = v;
          if (v && _precoVendaCtrl.text.trim().isEmpty) {
            _precoVendaCtrl.text = _valorSetCtrl.text;
          }
        }),
      ),
      if (ligado) ...[
        TextFormField(
          controller: _precoVendaCtrl,
          decoration: InputDecoration(labelText: t.lojaPrecoVendaLabel),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: _validarPreco,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: kEstadosLoja.contains(_estadoLoja) ? _estadoLoja : kEstadoNovoSelado,
          decoration: InputDecoration(labelText: t.lojaEstadoLabel),
          items: [
            DropdownMenuItem(value: kEstadoNovoSelado, child: Text(t.lojaEstadoNovoSelado)),
            DropdownMenuItem(value: kEstadoUsadoCompleto, child: Text(t.lojaEstadoUsadoCompleto)),
            DropdownMenuItem(value: kEstadoUsadoSemCaixa, child: Text(t.lojaEstadoUsadoSemCaixa)),
          ],
          onChanged: (v) => setState(() => _estadoLoja = v),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _idadeCtrl,
          decoration: InputDecoration(labelText: t.lojaIdadeLabel, hintText: '9+'),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _descricaoLojaCtrl,
          decoration: InputDecoration(labelText: t.lojaDescricaoLabel),
          maxLength: 500,
          maxLines: 3,
        ),
      ],
      if (s != null && !s.vendido && !_vendido && s.quantidade > 0)
        OutlinedButton.icon(
          onPressed: _aGuardar ? null : _venderUmaUnidade,
          icon: const Icon(Icons.sell_outlined),
          label: Text(t.lojaVenderUmaButton),
        ),
    ];
  }

  Future<void> _venderUmaUnidade() async {
    final s = widget.set!;
    final t = AppLocalizations.of(context)!;

    // A venda parte do que está guardado; alterações por guardar no
    // formulário perdiam-se ao fechar o ecrã.
    if (_temAlteracoes) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t.lojaVenderGuardarPrimeiro)));
      return;
    }

    final formKey = GlobalKey<FormState>();
    var texto = (s.precoVenda ?? s.valorSet).toString();
    final valor = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.lojaVenderUmaButton),
        content: Form(
          key: formKey,
          child: TextFormField(
            initialValue: texto,
            autofocus: true,
            decoration: InputDecoration(labelText: t.setValorVendaLabel),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: _validarPreco,
            onChanged: (v) => texto = v,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.pop(context, _lerPreco(texto));
            },
            child: Text(t.lojaVenderConfirmar),
          ),
        ],
      ),
    );
    if (valor == null || !mounted) return;

    setState(() => _aGuardar = true);
    try {
      await ref
          .read(setsRepositoryProvider)
          .venderUmaUnidade(s.id!, valorVenda: valor, dataVenda: DateTime.now());
    } catch (_) {
      // Ex: a última unidade foi entretanto vendida noutro dispositivo.
      if (!mounted) return;
      setState(() => _aGuardar = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.lojaVenderErro)));
      return;
    }
    if (!mounted) return;
    ref.read(syncControllerProvider.notifier).sincronizarLoja();
    Navigator.of(context).pop();
  }

  Future<void> _confirmarEApagar() async {
    final s = widget.set;
    if (s == null) return;
    final t = AppLocalizations.of(context)!;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mysetsScreenDialogDeleteTitle),
        content: Text(t.mysetsScreenDialogDeleteContent(s.descricao, s.numeroSet)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            child: Text(t.commonDelete),
          ),
        ],
      ),
    );

    if (confirmado == true && mounted) {
      await ref.read(setsRepositoryProvider).delete(s.id!);
      if (!mounted) return;
      ref.read(syncControllerProvider.notifier).sincronizarLoja();
      Navigator.of(context).pop();
    }
  }

  /// Constrói os dois cards com as diferenças calculadas
  Widget _buildCardsDiferenca() {
    final t = AppLocalizations.of(context)!;

    final valorSet = double.tryParse(_valorSetCtrl.text.replaceAll(',', '.')) ?? 0.0;
    final valorComprado = double.tryParse(_valorCompradoCtrl.text.replaceAll(',', '.')) ?? 0.0;

    // Cálculo da diferença em Euros (Valor Pago - Valor de Tabela )
    final diferencaEuros =  valorComprado - valorSet;

    // Cálculo da percentagem de diferença (com base no valor de tabela)
    final diferencaPerc = diferencaEuros != 0 ? ((valorComprado * 100) / valorSet) - 100 : 0.0;

    // Cores dinâmicas: verde se comprou abaixo do valor de tabela (poupou/lucrou), vermelho se pagou a mais
    final color = diferencaEuros <= 0 ? Colors.green.shade700 : Colors.red.shade700;

    return Row(
      children: [
        Expanded(
          child: Card(
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    t.setLabelDiferenca("€"),
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${diferencaEuros >= 0 ? '+' : ''}${diferencaEuros.toStringAsFixed(2)} €',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Card(
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Text(
                    t.setLabelDiferenca("%"),
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${diferencaPerc >= 0 ? '' : ''}${diferencaPerc.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: color,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<bool> _confirmarSair() async {
    final t = AppLocalizations.of(context)!;

    // Se não houver alterações, deixa sair diretamente
    if (!_temAlteracoes) return true;

    final Sair = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.setDialogLeaveTitle),
        content: Text(t.setDialogLeaveContent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(t.commonCancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(t.setDialogSave),
          ),
        ],
      ),
    );

    return Sair ?? false;
  }

  /**
   *  Valida se existiram alterações
   *
   */
  bool get _temAlteracoes {
    final s = widget.set;
    if (!_aEditar) {
      // Modo CRIAÇÃO: considera alterado se qualquer campo principal tiver conteúdo
      return _numeroSetCtrl.text.isNotEmpty ||
          _descricaoCtrl.text.isNotEmpty ||
          _valorSetCtrl.text.isNotEmpty ||
          _valorCompradoCtrl.text.isNotEmpty ||
          _temaSelecionado != null;
    }

    // Modo EDIÇÃO: compara com os dados originais
    return _numeroSetCtrl.text != (s?.numeroSet.toString() ?? '') ||
        _descricaoCtrl.text != (s?.descricao ?? '') ||
        _anoCtrl.text != (s?.ano?.toString() ?? '') ||
        _valorSetCtrl.text != (s?.valorSet.toString() ?? '') ||
        _valorCompradoCtrl.text != (s?.valorComprado.toString() ?? '') ||
        _quantidadeCtrl.text != (s?.quantidade ?? 1).toString() ||
        _valorVendaCtrl.text != (s?.valorVenda?.toString() ?? '') ||
        _notasCtrl.text != (s?.notas ?? '') ||
        _pecasCtrl.text != (s?.pecas?.toString() ?? '') ||
        _temaSelecionado != s?.tema ||
        _dataCompra != s?.dataCompra ||
        _dataVenda != s?.dataVenda ||
        _vendido != (s?.vendido ?? false) ||
        _paraVenda != (s?.paraVenda ?? false) ||
        _precoVendaCtrl.text != (s?.precoVenda?.toString() ?? '') ||
        _estadoLoja != s?.estadoLoja ||
        _idadeCtrl.text != (s?.idade ?? '') ||
        _descricaoLojaCtrl.text != (s?.descricaoLoja ?? '');
  }

  Widget _temaField(List<String> temas) {
    final t = AppLocalizations.of(context)!;

    // Permite escolher um tema existente OU escrever um novo — não
    // obriga a ir a outro ecrã só para criar um tema.
    return Autocomplete<String>(
      initialValue: TextEditingValue(text: _temaSelecionado ?? ''),
      optionsBuilder: (input) {
        if (input.text.isEmpty) return temas;
        return temas.where((t) => t.toLowerCase().contains(input.text.toLowerCase()));
      },
      onSelected: (t) => _temaSelecionado = t,
      fieldViewBuilder: (context, controller, focusNode, onSubmit) {
        return TextFormField(
          controller: controller,
          focusNode: focusNode,
          decoration: InputDecoration(
            labelText: t.setThemeLabel,
            helperText: t.setThemeHelper,
          ),
          onChanged: (v) => _temaSelecionado = v,
          validator: (v) => (v == null || v.trim().isEmpty) ? t.setValidator : null,
        );
      },
    );
  }

  Widget _dataField({
    required String label,
    required DateTime? valor,
    required ValueChanged<DateTime?> onEscolher,
  }) {
    final t = AppLocalizations.of(context)!;

    return InkWell(
      onTap: () async {
        final agora = DateTime.now();
        final escolhida = await showDatePicker(
          context: context,
          initialDate: valor ?? agora,
          firstDate: DateTime(2000),
          lastDate: DateTime(agora.year + 1),
        );
        if (escolhida != null) onEscolher(escolhida);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(valor == null ? t.setDataHelper : _dateFormat.format(valor)),
      ),
    );
  }

  Future<void> _pesquisarBrickset() async {
    final t = AppLocalizations.of(context)!;

    final service = await obterBricksetServiceQuandoPronto(ref);
    if (service == null) {
      final configurar = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(t.apiKeyDialogTitle),
          content: Text(
              t.setBricksetDialogContent),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(t.setBricksetDialogNo)),
            FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(t.setBricksetDialogSim)),
          ],
        ),
      );
      if (configurar == true && mounted) {
        await showBricksetApiKeyDialog(context, ref);
      }
      return;
    }

    final numero = _numeroSetCtrl.text.trim();

    // Se já houver um número de set válido escrito, tenta ir logo direto
    // a esse set (uma única chamada) em vez de abrir sempre a pesquisa.
    if (numero.isNotEmpty && int.tryParse(numero) != null) {
      setState(() => _aPesquisarBrickset = true);
      try {
        final resultado = await service.getBySetNumber(numero);
        if (!mounted) return;
        if (resultado != null) {
          _aplicarResultadoBrickset(resultado);
          return;
        }
        // Não encontrou exatamente esse número — cai para a pesquisa livre.
      } on BricksetException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
        }
      } finally {
        // Este service é criado ad-hoc (não vem de um provider gerido
        // pelo Riverpod), por isso temos de o fechar nós, senão a ligação
        // http fica aberta.
        service.dispose();
        if (mounted) setState(() => _aPesquisarBrickset = false);
      }
    } else {
      service.dispose();
    }

    if (!mounted) return;
    final escolhido = await showBricksetSearchSheet(context, ref, queryInicial: numero);
    if (escolhido != null) _aplicarResultadoBrickset(escolhido);
  }

  /// Preenche o formulário com os dados vindos do Brickset. Só toca em
  /// imagem, número de peças, ano de lançamento e nome (descrição) —
  /// NUNCA mexe em tema, valor de tabela, valor pago ou qualquer outro
  /// campo financeiro, que ficam sempre por conta do utilizador.
  void _aplicarResultadoBrickset(BricksetSet s) {
    setState(() {
      if (s.idadeSugerida != null) _idadeCtrl.text = s.idadeSugerida!;

      if(_aEditar){
        _numeroSetCtrl.text = s.number;
        _descricaoCtrl.text = s.descricaoSugerida;
        if (s.year != null) _anoCtrl.text = '${s.year}';
        if (s.pieces != null) _pecasCtrl.text = '${s.pieces}';
        _imagemUrl = s.imageUrl ?? s.thumbnailUrl;
        _temaSelecionado = s.theme;
      }else{
        _numeroSetCtrl.text = s.number;
        _descricaoCtrl.text = s.descricaoSugerida;
        if (s.year != null) _anoCtrl.text = '${s.year}';
        if (s.pieces != null) _pecasCtrl.text = '${s.pieces}';
        _imagemUrl = s.imageUrl ?? s.thumbnailUrl;
        _temaSelecionado = s.theme;
        if (s.precoSugeridoEUR != null) _valorSetCtrl.text = '${s.precoSugeridoEUR}';

      }


    });
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    final t = AppLocalizations.of(context)!;

    setState(() => _aGuardar = true);

    final novoSet = LegoSet(
      id: widget.set?.id,
      numeroSet: int.parse(_numeroSetCtrl.text),
      tema: (_temaSelecionado ?? '').trim().isEmpty ? t.setNoThemeLabel : _temaSelecionado!.trim(),
      descricao: _descricaoCtrl.text.trim(),
      ano: int.tryParse(_anoCtrl.text),
      valorSet: double.parse(_valorSetCtrl.text),
      valorComprado: double.parse(_valorCompradoCtrl.text),
      dataCompra: _dataCompra,
      quantidade: int.parse(_quantidadeCtrl.text),
      vendido: _vendido,
      valorVenda: _vendido ? double.tryParse(_valorVendaCtrl.text) : null,
      dataVenda: _vendido ? _dataVenda : null,
      notas: _notasCtrl.text.trim().isEmpty ? null : _notasCtrl.text.trim(),
      imagemUrl: _imagemUrl,
      pecas: int.tryParse(_pecasCtrl.text),
      paraVenda: _paraVenda && !_vendido,
      precoVenda: _lerPreco(_precoVendaCtrl.text),
      estadoLoja: _estadoLoja ?? (_paraVenda ? kEstadoNovoSelado : null),
      idade: _idadeCtrl.text.trim().isEmpty ? null : _idadeCtrl.text.trim(),
      descricaoLoja:
      _descricaoLojaCtrl.text.trim().isEmpty ? null : _descricaoLojaCtrl.text.trim(),
    );

    final repo = ref.read(setsRepositoryProvider);
    if (_aEditar) {
      await repo.update(novoSet);
    } else {
      await repo.add(novoSet);
    }

    if (!mounted) return;
    ref.read(syncControllerProvider.notifier).sincronizarLoja();
    Navigator.of(context).pop();
  }
}
