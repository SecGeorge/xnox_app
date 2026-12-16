import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/features/entrenamiento_funcional/dominio/metodologia.dart';
import 'package:xnox_app/features/rutinas_admin/dominio/guia_rutinas.dart';

/// Abre la guía del editor de rutinas: para qué sirve cada tipo de bloque y
/// cada cuadro, más la leyenda. Con [tipo] abre directo en ese tipo.
Future<void> mostrarGuiaRutinas(BuildContext context, {String? tipo}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColores.superficie,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => _HojaGuia(tipoInicial: tipo),
  );
}

class _HojaGuia extends StatefulWidget {
  final String? tipoInicial;

  const _HojaGuia({this.tipoInicial});

  @override
  State<_HojaGuia> createState() => _HojaGuiaState();
}

class _HojaGuiaState extends State<_HojaGuia> {
  static const _leyenda = 'LEYENDA';
  late String _elegido = guiaTipos.containsKey(widget.tipoInicial) ? widget.tipoInicial! : Metodologia.todas.first.valor;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
              child: Row(
                children: [
                  Icon(Icons.help_outline_rounded, color: AppColores.primario),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '¿Cómo se usa cada tipo de rutina?',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColores.primario),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (final t in Metodologia.todas) _chip(t.valor, t.texto, t.icono, t.color),
                  _chip(_leyenda, 'Leyenda', Icons.info_outline_rounded, AppColores.primario),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: _elegido == _leyenda ? _contenidoLeyenda() : _contenidoTipo(Metodologia.de(_elegido)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String valor, String texto, IconData icono, Color color) {
    final activo = _elegido == valor;
    return Padding(
      padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
      child: GestureDetector(
        onTap: () => setState(() => _elegido = valor),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: activo ? color.withValues(alpha: 0.12) : AppColores.fondo,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: activo ? color : Colors.transparent),
          ),
          child: Row(
            children: [
              Icon(icono, size: 16, color: color),
              const SizedBox(width: 6),
              Text(texto, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: activo ? color : AppColores.textoPrincipal)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _subtitulo(String texto) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      texto.toUpperCase(),
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppColores.textoSecundario),
    ),
  );

  List<Widget> _cuadros(List<(String, String)> cuadros) => [
    for (final (nombre, texto) in cuadros)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(nombre, style: TextStyle(fontWeight: FontWeight.w700, color: AppColores.primario)),
            Text(texto, style: const TextStyle(fontSize: 13, color: AppColores.textoSecundario)),
          ],
        ),
      ),
  ];

  List<Widget> _contenidoTipo(Metodologia m) {
    final g = guiaTipos[m.valor]!;
    return [
      Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: m.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
            child: Icon(m.icono, color: m.color),
          ),
          const SizedBox(width: 10),
          Text(m.texto, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: m.color)),
        ],
      ),
      const SizedBox(height: 10),
      Text(g.para, style: const TextStyle(fontSize: 14.5)),
      const SizedBox(height: 4),
      Text.rich(
        TextSpan(children: [
          const TextSpan(text: 'Cuándo usarlo: ', style: TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: g.cuando),
        ]),
        style: const TextStyle(fontSize: 13.5, color: AppColores.textoSecundario),
      ),
      _subtitulo('Cómo se arma'),
      for (var i = 0; i < g.pasos.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text('${i + 1}. ${g.pasos[i]}', style: const TextStyle(fontSize: 13.5)),
        ),
      _subtitulo('Qué es cada cuadro'),
      ..._cuadros(g.cuadros),
      if (g.nota != null)
        Text(g.nota!, style: const TextStyle(fontSize: 12.5, color: AppColores.textoSecundario)),
      const SizedBox(height: 6),
      GestureDetector(
        onTap: () => setState(() => _elegido = _leyenda),
        child: Text(
          'Los cuadros comunes (por lado, RPE, observaciones...) están en la leyenda.',
          style: TextStyle(fontSize: 12.5, color: AppColores.primario, decoration: TextDecoration.underline),
        ),
      ),
    ];
  }

  List<Widget> _contenidoLeyenda() => [
    Text('Leyenda', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColores.primario)),
    _subtitulo('Cuadros de todos los tipos'),
    ..._cuadros(leyendaComun),
    _subtitulo('Escala de esfuerzo (RPE de Borg)'),
    for (final b in Rpe.bandas)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Container(
              width: 46,
              padding: const EdgeInsets.symmetric(vertical: 2),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: b.color, borderRadius: BorderRadius.circular(6)),
              child: Text('${b.desde}-${b.hasta}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: b.texto, style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: ' · ${b.detalle}'),
                ]),
                style: const TextStyle(fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    _subtitulo('Colores de los mensajes'),
    for (final (color, texto) in leyendaAvisos)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: Color(color), shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(child: Text(texto, style: const TextStyle(fontSize: 13))),
          ],
        ),
      ),
  ];
}
