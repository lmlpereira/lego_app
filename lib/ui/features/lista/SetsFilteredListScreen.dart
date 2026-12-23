import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lego_app/ui/features/lista/edit_set_screen_new.dart';

import '../../../data/auth_providers.dart';
import '../../../data/providers.dart';
import '../../../data/repositories/sets_repository.dart';
import '../../../data/sync_providers.dart';
import '../../../l10n/generated/app_localizations.dart';

final _moeda = NumberFormat.currency(locale: 'pt_PT', symbol: '€');
final _data = DateFormat('dd/MM/yyyy');

/// Ecrã de lista reutilizável, usado a partir do dashboard (ex: sets de
/// um ano, de um tema, ou todos os vendidos). Recebe um [filtro] em vez
/// de uma lista já calculada, e observa `todosOsSetsProvider` — assim
/// fica sempre atualizado (ex: depois de editares ou apagares um set
/// aqui dentro, a lista reflete isso de imediato, tal como a lista
/// principal).
class SetsFilteredListScreen extends ConsumerStatefulWidget {
  final String titulo;
  final bool Function(LegoSet) filtro;

  const SetsFilteredListScreen({
    super.key,
    required this.titulo,
    required this.filtro,
  });

  @override
  ConsumerState<SetsFilteredListScreen> createState() =>
      _SetsFilteredListScreenState();
}

class _SetsFilteredListScreenState extends ConsumerState<SetsFilteredListScreen> {
  final _pesquisaCtrl = TextEditingController();
  String _pesquisa = '';
  bool _soAVenda = false;

  @override
  void dispose() {
    _pesquisaCtrl.dispose();
    super.dispose();
  }

  bool _correspondePesquisa(LegoSet s) {
    if (_pesquisa.isEmpty) return true;
    final termo = _pesquisa.toLowerCase();
    return s.numeroSet.toString().contains(termo) ||
        s.descricao.toLowerCase().contains(termo);
  }

  @override
  Widget build(BuildContext context) {
    final setsAsync = ref.watch(todosOsSetsProvider);
    final t = AppLocalizations.of(context)!;
    
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo),
        actions: [
          if (ref.watch(donoDaLojaProvider))
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilterChip(
                label: Text(t.lojaTagAVenda),
                selected: _soAVenda,
                onSelected: (v) => setState(() => _soAVenda = v),
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: TextField(
              controller: _pesquisaCtrl,
              onChanged: (v) => setState(() => _pesquisa = v),
              decoration: InputDecoration(
                hintText: t.mysetsScreenSearch,
                prefixIcon: const Icon(Icons.search, size: 20),
                isDense: true,
                filled: true,
                fillColor: Theme.of(context).colorScheme.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(24),
                  borderSide: BorderSide.none,
                ),
                suffixIcon: _pesquisa.isEmpty
                    ? null
                    : IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: () {
                    _pesquisaCtrl.clear();
                    setState(() => _pesquisa = '');
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      body: setsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(t.mysetsScreenLoadingError(e))),
        data: (todos) {
          final sets = todos
              .where(widget.filtro)
              .where(_correspondePesquisa)
              .where((s) => !_soAVenda || (s.paraVenda && !s.vendido))
              .toList();

          if (sets.isEmpty) {
            return Center(
              child: Text(
                _pesquisa.isEmpty
                    ? t.setfilteredNoResults
                    : t.setfilteredNoResultsFilter(_pesquisa),
                textAlign: TextAlign.center,
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    t.setfilteredResults(sets.length),
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.outline),
                  ),
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: sets.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, i) {
                    final set = sets[i];
                    return Dismissible(
                      key: ValueKey(set.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: Theme.of(context).colorScheme.errorContainer,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Icon(Icons.delete, color: Theme.of(context).colorScheme.onErrorContainer),
                      ),
                      confirmDismiss: (_) => _confirmarApagar(context, set),
                      onDismissed: (_) async {
                        final sync = ref.read(syncControllerProvider.notifier);
                        await ref.read(setsRepositoryProvider).delete(set.id!);
                        sync.sincronizarLoja();
                      },
                      child: _LinhaSet(
                        set: set,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => EditSetScreenNew(set: set)),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<bool> _confirmarApagar(BuildContext context, LegoSet set) async {
    final t = AppLocalizations.of(context)!;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(t.mysetsScreenDialogDeleteTitle),
        content: Text(t.mysetsScreenDialogDeleteContent(set.descricao, set.numeroSet)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(t.commonCancel)),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
            child: Text(t.commonDelete),
          ),
        ],
      ),
    );
    return confirmado ?? false;
  }
}

class _LinhaSet extends StatelessWidget {
  final LegoSet set;
  final VoidCallback onTap;

  const _LinhaSet({required this.set, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context)!;

    final detalhes = <String>[
      set.tema,
      if (set.dataCompra != null) t.setfilteredRowBuyDate(_data.format(set.dataCompra!)),
      if (set.quantidade > 1) 'x${set.quantidade}',
    ].join(' · ');
    return ListTile(
      onTap: onTap,
      title: Text('${set.numeroSet} — ${set.descricao}'),
      subtitle: Text(detalhes),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(_moeda.format(set.valorComprado)),
          if (set.vendido)
            Text(
              set.valorVenda != null
                  ? t.setfilteredRowVendidoValue(_moeda.format(set.valorVenda!))
                  : t.setfilteredRowVendido,
              style: const TextStyle(color: Colors.green, fontSize: 12),
            )
          else if (set.paraVenda)
            Text(
              t.lojaTagAVenda,
              style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12),
            ),
        ],
      ),
    );
  }
}