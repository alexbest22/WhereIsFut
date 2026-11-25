/// Quantidade com o substantivo concordando em número, em português do Brasil.
///
/// Somente 1 fica no singular: `0 gols`, `1 gol`, `2 gols`.
String plural(int count, String singular, String pluralForm) =>
    '$count ${count == 1 ? singular : pluralForm}';
