import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Color de la hora, la señal y la batería en iPhone, según lo que tienen
/// debajo. Manda la más interna que esté bajo la barra, así que un AppBar o una
/// foto que se va al desplazar se resuelven solos. Android no se toca: ahí ya
/// lo decide el tema del sistema.
class BarraEstado extends StatelessWidget {
  /// Textos oscuros, para los fondos claros de la app.
  const BarraEstado.sobreClaro({super.key, required this.child})
    : _estilo = SystemUiOverlayStyle.dark;

  /// Textos blancos, para fotos y cámara.
  const BarraEstado.sobreFoto({super.key, required this.child})
    : _estilo = SystemUiOverlayStyle.light;

  final SystemUiOverlayStyle _estilo;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (defaultTargetPlatform != TargetPlatform.iOS) return child;
    return AnnotatedRegion<SystemUiOverlayStyle>(value: _estilo, child: child);
  }
}
