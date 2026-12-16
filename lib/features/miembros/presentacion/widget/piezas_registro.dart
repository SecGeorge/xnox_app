import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';

/// Escribe en MAYÚSCULAS, como los campos del formulario de miembro del web.
class MayusculasFormatter extends TextInputFormatter {
  const MayusculasFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

String fechaIso(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// "2026-12-10" → "10/12/2026".
String fechaCorta(String? iso) {
  if (iso == null || iso.length < 10) return '';
  final p = iso.substring(0, 10).split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}

String soles(double v) => 'S/ ${NumberFormat('#,##0.00', 'es').format(v)}';

double? leerMonto(String texto) =>
    double.tryParse(texto.trim().replaceAll(',', '.'));

/// Aviso con un solo botón (equivale a los `Utiles.mensajeAlerta` del web).
Future<void> avisar(
  BuildContext context, {
  required String titulo,
  required String mensaje,
  IconData icono = Icons.info_outline_rounded,
  Color? color,
}) {
  final c = color ?? AppColores.advertencia;
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColores.superficie,
      icon: Icon(icono, color: c, size: 34),
      title: Text(titulo, textAlign: TextAlign.center),
      content: Text(mensaje, textAlign: TextAlign.center),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Aceptar'),
        ),
      ],
    ),
  );
}

/// Elige un asesor buscando por nombre, DNI o usuario (como `filtrarAsesor`).
/// Devuelve `(true, id)` al elegir (id null = "ninguno"), `(false, null)` si
/// se cierra sin elegir.
Future<(bool, int?)> elegirAsesor(
  BuildContext context, {
  required List<Asesor> asesores,
  required String titulo,
  bool permitirNinguno = true,
}) async {
  final r = await mostrarHojaModerna<(bool, int?)>(
    context,
    builder: (_) => _HojaAsesores(
      asesores: asesores,
      titulo: titulo,
      permitirNinguno: permitirNinguno,
    ),
  );
  return r ?? (false, null);
}

class _HojaAsesores extends StatefulWidget {
  final List<Asesor> asesores;
  final String titulo;
  final bool permitirNinguno;

  const _HojaAsesores({
    required this.asesores,
    required this.titulo,
    required this.permitirNinguno,
  });

  @override
  State<_HojaAsesores> createState() => _HojaAsesoresState();
}

class _HojaAsesoresState extends State<_HojaAsesores> {
  String _q = '';

  static String _normalizar(String t) => t
      .toLowerCase()
      .replaceAll(RegExp('[áàä]'), 'a')
      .replaceAll(RegExp('[éèë]'), 'e')
      .replaceAll(RegExp('[íìï]'), 'i')
      .replaceAll(RegExp('[óòö]'), 'o')
      .replaceAll(RegExp('[úùü]'), 'u');

  List<Asesor> get _filtrados {
    final partes = _normalizar(
      _q,
    ).trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return widget.asesores.where((a) {
      final texto = _normalizar('${a.dni} ${a.nombre} ${a.usuario}');
      return partes.every(texto.contains);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final lista = _filtrados;
    return HojaModerna(
      icono: Icons.support_agent_rounded,
      titulo: widget.titulo,
      subtitulo: 'Busca por nombre, DNI o usuario',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            autofocus: false,
            onChanged: (v) => setState(() => _q = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Buscar asesor',
            ),
          ),
          const SizedBox(height: AppEspaciado.sm),
          if (widget.permitirNinguno)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.block_rounded),
              title: const Text('Ninguno'),
              onTap: () => Navigator.of(context).pop((true, null)),
            ),
          if (lista.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppEspaciado.lg),
              child: Text(
                'No hay usuarios con ese nombre',
                style: TextStyle(color: AppColores.textoSecundario),
              ),
            ),
          for (final a in lista)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(a.nombre),
              subtitle: Text(
                [
                  a.dni.isEmpty ? 'Sin DNI' : 'DNI ${a.dni}',
                  if (a.usuario.isNotEmpty && a.usuario != a.dni)
                    'usuario ${a.usuario}',
                ].join(' · '),
              ),
              onTap: () => Navigator.of(context).pop((true, a.id)),
            ),
        ],
      ),
    );
  }
}

/// Campo de solo lectura que abre algo al tocarlo (fecha, asesor…).
class CampoSelector extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final IconData icono;
  final VoidCallback onTap;
  final String? error;
  final VoidCallback? onLimpiar;

  const CampoSelector({
    super.key,
    required this.etiqueta,
    required this.valor,
    required this.icono,
    required this.onTap,
    this.error,
    this.onLimpiar,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: etiqueta,
          prefixIcon: Icon(icono),
          errorText: error,
          suffixIcon: valor.isNotEmpty && onLimpiar != null
              ? IconButton(
                  icon: const Icon(Icons.close_rounded),
                  onPressed: onLimpiar,
                )
              : const Icon(Icons.expand_more_rounded),
        ),
        isEmpty: valor.isEmpty,
        child: Text(
          valor,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 15, color: AppColores.textoPrincipal),
        ),
      ),
    );
  }
}
