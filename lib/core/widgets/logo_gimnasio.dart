import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/tema/controlador_marca.dart';
import 'package:xnox_app/core/widgets/imagen_red.dart';

/// Logo del gimnasio al que apunta la app, sin marco: solo la imagen. Si no
/// tiene logo o no carga, muestra el predeterminado: el del icono de la app.
///
/// Si el logo de la web es blanco y se pierde sobre fondos claros, el admin
/// sube otro solo para la app (Ajustes → Logo y colores de la app).
class LogoGimnasio extends StatelessWidget {
  final double tamano;

  /// Muestra el nombre del gimnasio al lado del logo.
  final bool conNombre;
  final Color? colorNombre;

  const LogoGimnasio({
    super.key,
    this.tamano = 40,
    this.conNombre = false,
    this.colorNombre,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<MarcaGimnasio>(
      valueListenable: ControladorMarca.instancia.marca,
      builder: (context, marca, _) {
        final logo = _Logo(marca: marca, tamano: tamano);
        if (!conNombre || (marca.nombre ?? '').isEmpty) return logo;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            logo,
            const SizedBox(width: AppEspaciado.sm + 2),
            Flexible(
              child: Text(
                marca.nombre!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: tamano * 0.42,
                  fontWeight: FontWeight.w700,
                  color: colorNombre ?? AppColores.textoPrincipal,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Logo extends StatelessWidget {
  final MarcaGimnasio marca;
  final double tamano;

  const _Logo({required this.marca, required this.tamano});

  @override
  Widget build(BuildContext context) {
    // El mismo dibujo del icono de la app. Va sobre un recuadro blanco porque
    // es negro: así se ve igual en fondos claros y sobre el color de marca.
    final predeterminado = Container(
      width: tamano,
      height: tamano,
      padding: EdgeInsets.all(tamano * 0.16),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColores.borde),
        borderRadius: BorderRadius.circular(tamano * 0.22),
      ),
      child: Image.asset(
        'assets/imagenes/marca/isotipo_xnox.png',
        fit: BoxFit.contain,
        semanticLabel: 'XNOX SOFT',
      ),
    );
    final url = marca.logoUrl;
    if (url == null || url.isEmpty) return predeterminado;
    return SizedBox(
      width: tamano,
      height: tamano,
      child: imagenRed(
        url,
        fit: BoxFit.contain,
        cacheWidth: (tamano * 3).ceil(),
        errorBuilder: (_, _, _) => predeterminado,
      ),
    );
  }
}
