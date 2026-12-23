/// Só esta conta publica na loja Bricks4You. Os outros utilizadores da app
/// nunca escrevem em `loja/` (as regras do Firestore recusariam, e isso
/// faria falhar o batch inteiro da sincronização).
///
/// As regras de `loja/` no Firestore têm de estar publicadas com este mesmo
/// uid; sem elas, a sincronização desta conta falha com permission-denied.
const kLojaOwnerUid = 'xvITdwN4EOZnY8D6BbqpzwFAmSr1';
const kLojaUrl = 'https://bricks4you.vercel.app';

/// Valores de `estado` aceites pela loja e pelas regras do Firestore.
const kEstadoNovoSelado = 'novo-selado';
const kEstadoUsadoCompleto = 'usado-completo';
const kEstadoUsadoSemCaixa = 'usado-sem-caixa';
const kEstadosLoja = [kEstadoNovoSelado, kEstadoUsadoCompleto, kEstadoUsadoSemCaixa];
