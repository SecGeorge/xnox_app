import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/features/login/dominio/entidades/sucursal.dart';

/// Hoja para que el personal con varias sedes elija con cuál trabajar.
/// Devuelve la sede elegida, o null si la cerró sin elegir.
Future<Sucursal?> mostrarHojaElegirSede(
  BuildContext context, {
  required List<Sucursal> sedes,
  int? actual,
}) {
  return mostrarHojaModerna<Sucursal>(
    context,
    builder: (ctx) => HojaModerna(
      icono: Icons.store_mall_directory_rounded,
      titulo: '¿En qué sede vas a trabajar?',
      subtitulo: 'Puedes cambiarla luego en Ajustes',
      child: GrupoFilas(
        filas: [
          for (final sede in sedes)
            FilaApp(
              onTap: () => Navigator.of(ctx).pop(sede),
              inicio: IconoSuave(Icons.location_on_rounded),
              titulo: sede.nombre,
              fin: sede.id == actual
                  ? Icon(Icons.check_circle_rounded, color: AppColores.primario)
                  : const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColores.textoSecundario,
                    ),
            ),
        ],
      ),
    ),
  );
}
