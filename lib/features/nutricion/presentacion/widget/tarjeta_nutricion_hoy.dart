import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion_hoy.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

/// Nutrición de hoy en el inicio del socio: qué le toca comer y cuántas
/// calorías y proteínas le faltan para su objetivo.
class TarjetaNutricionHoy extends StatelessWidget {
  final NutricionHoy hoy;

  /// Abre el plan del entrenador.
  final VoidCallback onPlan;

  /// Abre Nutrición (registrar, metas, datos).
  final VoidCallback onNutricion;

  const TarjetaNutricionHoy({
    super.key,
    required this.hoy,
    required this.onPlan,
    required this.onNutricion,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _comida(),
        const SizedBox(height: AppEspaciado.sm + 4),
        hoy.tieneMetas ? _metas() : _faltanDatos(),
      ],
    );
  }

  Widget _comida() {
    final toca = hoy.toca;
    if (toca != null) {
      final a = toca.aporte;
      return PortadaNutricion(
        foto: FotosNutricion.de(toca.tiempo.clave),
        icono: toca.tiempo.icono,
        chip: toca.hora.isEmpty ? 'Te toca' : 'Te toca · ${toca.hora}',
        alto: 140,
        titulo: toca.nombre,
        detalle: toca.pendientes
            .map((i) => '${i.alimento.nombre} (${gramosTexto(i.cantidadG)})')
            .join(', '),
        pie: [
          DatoPie(
            icono: Icons.local_fire_department_rounded,
            valor: Nutriente.kcal.formato(a['kcal'] ?? 0),
            pie: 'calorías',
          ),
          DatoPie(
            icono: Icons.fitness_center_rounded,
            valor: Nutriente.proteina.formato(a['proteina'] ?? 0),
            pie: 'proteínas',
          ),
        ],
        onTap: onPlan,
      );
    }
    final completo = hoy.planCompleto;
    return PortadaNutricion(
      foto: FotosNutricion.plato,
      icono: completo ? Icons.check_circle_rounded : Icons.restaurant_rounded,
      chip: completo ? 'Plan de hoy' : 'Tu comida de hoy',
      alto: 120,
      titulo: completo ? '¡Completaste tu plan!' : 'Registra lo que comes',
      detalle: completo
          ? 'Ya registraste todas las comidas de hoy'
          : 'Aún no tienes un plan de tu entrenador',
      onTap: completo ? onPlan : onNutricion,
    );
  }

  Widget _metas() {
    return TarjetaPlana(
      onTap: onNutricion,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.flag_rounded, size: 18, color: AppColores.primario),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Tu objetivo: ${hoy.objetivo.toLowerCase()}',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColores.textoPrincipal,
                  ),
                ),
              ),
            ],
          ),
          for (final n in const [Nutriente.kcal, Nutriente.proteina])
            if (hoy.resumen.meta(n.clave) case final meta?) ...[
              const SizedBox(height: AppEspaciado.md - 2),
              BarraMeta(
                nutriente: n,
                valor: hoy.totales[n.clave] ?? 0,
                meta: meta,
              ),
            ],
        ],
      ),
    );
  }

  Widget _faltanDatos() {
    return TarjetaPlana(
      onTap: onNutricion,
      child: Row(
        children: [
          Icon(Icons.height_rounded, color: AppColores.primario),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Agrega tu altura y peso para saber cuántas calorías y '
              'proteínas necesitas al día.',
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: AppColores.textoPrincipal,
              ),
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: AppColores.textoSecundario,
          ),
        ],
      ),
    );
  }
}
