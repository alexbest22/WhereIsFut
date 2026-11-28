// Os lembretes locais existem só no app Android: no navegador, a página
// fechada não dispara nada sem servidor de push (plano Spark).
export 'reminder_platform_web.dart'
    if (dart.library.io) 'reminder_platform_io.dart';
