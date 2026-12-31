import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';

/// Páginas legales de XNOX. Apple y Google exigen que la política de
/// privacidad se pueda abrir desde la propia app.
class EnlacesLegales {
  const EnlacesLegales._();

  static final Uri privacidad = Uri.parse(
    'https://www.xnoxsoft.es/legal/privacidad/',
  );

  static Future<void> abrirPrivacidad(BuildContext context) async {
    var ok = false;
    try {
      ok = await launchUrl(privacidad, mode: LaunchMode.externalApplication);
    } catch (_) {
      /* sin navegador: se avisa abajo */
    }
    if (!ok && context.mounted) {
      mostrarMensaje(
        context,
        'No se pudo abrir la política de privacidad',
        tipo: TipoMensaje.error,
      );
    }
  }
}
