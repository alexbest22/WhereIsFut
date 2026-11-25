/// Número com casas decimais no formato do português do Brasil: vírgula como
/// separador (`60,5`, não `60.5`).
String decimal(num value, int digits) =>
    value.toStringAsFixed(digits).replaceAll('.', ',');
