import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/features/caja/datos/repositorio_caja.dart';
import 'package:xnox_app/features/caja/presentacion/caja_cerrada.dart';
import 'package:xnox_app/features/ventas/dominio/entidades/tipo_pago.dart';

/// Estado de la caja en el inicio del personal: qué turnos hay abiertos y,
/// si no hay ninguno, un botón para abrir caja.
class TarjetaEstadoCaja extends StatefulWidget {
  const TarjetaEstadoCaja({super.key});

  @override
  State<TarjetaEstadoCaja> createState() => TarjetaEstadoCajaState();
}

class TarjetaEstadoCajaState extends State<TarjetaEstadoCaja> {
  final _repo = RepositorioCaja();
  List<SesionCaja>? _abiertas;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    RepositorioCaja.aperturas.addListener(recargar);
    recargar();
  }

  @override
  void dispose() {
    RepositorioCaja.aperturas.removeListener(recargar);
    super.dispose();
  }

  /// La llama el inicio al deslizar para actualizar.
  Future<void> recargar() async {
    try {
      final abiertas = await _repo.abiertas();
      if (!mounted) return;
      setState(() {
        _abiertas = abiertas;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _abrir() => mostrarAbrirCaja(context);

  @override
  Widget build(BuildContext context) {
    final abiertas = _abiertas;
    // Mientras carga o sin conexión no se muestra nada: el aviso de caja
    // cerrada sigue saliendo al intentar cobrar.
    if (abiertas == null || _error) return const SizedBox.shrink();
    final abierta = abiertas.isNotEmpty;
    final color = abierta ? AppColores.exito : AppColores.advertencia;
    final detalle = abierta
        ? abiertas.map((s) => s.etiqueta).join('\n')
        : 'Ábrela para registrar pagos y ventas';

    return Padding(
      padding: const EdgeInsets.only(top: AppEspaciado.md),
      child: Material(
        color: AppColores.superficie,
        borderRadius: BorderRadius.circular(AppEspaciado.radio + 4),
        child: InkWell(
          onTap: abierta ? null : _abrir,
          borderRadius: BorderRadius.circular(AppEspaciado.radio + 4),
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppEspaciado.radio + 4),
              border: Border.all(color: color.withValues(alpha: 0.35)),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    abierta
                        ? Icons.point_of_sale_rounded
                        : Icons.lock_outline_rounded,
                    color: color,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.circle, size: 8, color: color),
                          const SizedBox(width: 6),
                          Text(
                            abierta
                                ? (abiertas.length == 1
                                      ? 'Caja abierta'
                                      : '${abiertas.length} cajas abiertas')
                                : 'Caja cerrada',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: AppColores.textoPrincipal,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        detalle,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColores.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!abierta)
                  FilledButton.icon(
                    onPressed: _abrir,
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: const Text('Abrir'),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
