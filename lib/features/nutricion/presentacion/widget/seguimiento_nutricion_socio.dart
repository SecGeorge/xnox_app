import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

String fechaCortaNutricion(String? iso) {
  final f = DateTime.tryParse(iso ?? '');
  if (f == null) return '—';
  return '${f.day.toString().padLeft(2, '0')}/'
      '${f.month.toString().padLeft(2, '0')}/${f.year}';
}

String _num1(double v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

/// Progreso hacia el peso objetivo, desde el primer control con peso.
class ProgresoPeso {
  final double inicio;
  final double meta;
  final double cambio;
  final int porcentaje;
  final bool haciaMeta;

  const ProgresoPeso(
    this.inicio,
    this.meta,
    this.cambio,
    this.porcentaje,
    this.haciaMeta,
  );

  /// null si falta el peso actual, la meta o algún control con peso.
  static ProgresoPeso? de(
    List<EvaluacionNutricion> historial, // más antiguo primero
    double? actual,
    double? meta,
  ) {
    final pesos = historial.where((e) => e.peso != null).toList();
    if (pesos.isEmpty || meta == null || actual == null) return null;
    final inicio = pesos.first.peso!;
    final total = inicio - meta;
    if (total.abs() < 0.1) return null;
    final pct = (((inicio - actual) / total) * 100).round().clamp(0, 100);
    final cambio = ((actual - inicio) * 10).round() / 10;
    final hacia = cambio == 0 || (cambio < 0) == (meta < inicio);
    return ProgresoPeso(inicio, meta, cambio, pct, hacia);
  }
}

/// Pestaña "Seguimiento": peso, % grasa y masa muscular con su cambio,
/// progreso al peso objetivo, próxima evaluación y los controles.
class SeguimientoNutricionSocio extends StatefulWidget {
  final ResumenNutricion resumen;
  final bool gestiona;
  final Future<void> Function() onCambio;

  const SeguimientoNutricionSocio({
    super.key,
    required this.resumen,
    required this.gestiona,
    required this.onCambio,
  });

  @override
  State<SeguimientoNutricionSocio> createState() =>
      _SeguimientoNutricionSocioState();
}

class _SeguimientoNutricionSocioState extends State<SeguimientoNutricionSocio> {
  final _repo = RepositorioNutricion();
  bool _guardando = false;

  ResumenNutricion get _r => widget.resumen;
  PerfilNutricion get _p => _r.perfil;

  List<EvaluacionNutricion> get _historial =>
      [..._r.evaluaciones]..sort((a, b) => a.fecha.compareTo(b.fecha));

  Future<void> _accion(Future<void> Function() f, String ok) async {
    setState(() => _guardando = true);
    try {
      await f();
      if (!mounted) return;
      mostrarMensaje(context, ok, tipo: TipoMensaje.exito);
      await widget.onCambio();
    } catch (e) {
      if (!mounted) return;
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _programar() async {
    final hoy = DateTime.now();
    final actual = DateTime.tryParse(_p.proximaEvaluacion ?? '');
    final f = await showDatePicker(
      context: context,
      initialDate: actual != null && !actual.isBefore(hoy)
          ? actual
          : hoy.add(const Duration(days: 30)),
      firstDate: hoy,
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: 'Próxima evaluación',
    );
    if (f == null) return;
    _accion(
      () => _repo.guardarSeguimiento(
        _p.miembroId,
        pesoObjetivo: _p.pesoObjetivo,
        proximaEvaluacion: isoFecha(f),
      ),
      'Próxima evaluación programada',
    );
  }

  Future<void> _nuevoControl() async {
    final ok = await mostrarHojaModerna<bool>(
      context,
      builder: (_) => _HojaControl(perfil: _p),
    );
    if (ok == true) await widget.onCambio();
  }

  Future<void> _eliminar(EvaluacionNutricion e) async {
    final ok = await confirmarDialog(
      context,
      titulo: '¿Eliminar el control del ${fechaCortaNutricion(e.fecha)}?',
      mensaje: 'También se quita su peso de la app.',
      icono: Icons.delete_outline_rounded,
      textoConfirmar: 'Sí, eliminar',
      peligro: true,
    );
    if (!ok) return;
    _accion(
      () => _repo.eliminarEvaluacion(_p.miembroId, e.id),
      'Control eliminado',
    );
  }

  @override
  Widget build(BuildContext context) {
    final historial = _historial;
    final progreso = ProgresoPeso.de(historial, _p.peso, _p.pesoObjetivo);
    final proxima = DateTime.tryParse(_p.proximaEvaluacion ?? '');
    final hoy = DateTime.now();
    final vencida =
        proxima != null &&
        proxima.isBefore(DateTime(hoy.year, hoy.month, hoy.day));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PortadaNutricion(
          foto: FotosApp.progreso,
          icono: Icons.insights_rounded,
          chip: 'Seguimiento',
          alto: 150,
          titulo: progreso == null
              ? (_p.peso == null ? 'Sin peso registrado' : '${_p.peso} kg')
              : '${progreso.porcentaje} % del objetivo',
          detalle: progreso == null
              ? (_p.pesoObjetivo == null
                    ? 'Fija un peso objetivo en Perfil para ver el avance'
                    : 'Meta: ${_p.pesoObjetivo} kg')
              : '${_num1(progreso.inicio)} kg → ${_p.peso} kg · meta '
                    '${_num1(progreso.meta)} kg',
          hechos: progreso == null ? null : (progreso.porcentaje / 10).round(),
          total: progreso == null ? null : 10,
          accion: widget.gestiona
              ? BotonFoto(
                  'Nuevo control',
                  icono: Icons.add_chart_rounded,
                  onTap: _nuevoControl,
                )
              : null,
        ),
        const SizedBox(height: AppEspaciado.md),
        Row(children: _metricas(historial)),
        const SizedBox(height: AppEspaciado.md),
        TarjetaPlana(
          onTap: widget.gestiona && !_guardando ? _programar : null,
          child: Row(
            children: [
              IconoSuave(
                Icons.event_rounded,
                color: vencida ? AppColores.error : AppColores.primario,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Próxima evaluación',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColores.textoSecundario,
                      ),
                    ),
                    Text(
                      proxima == null
                          ? 'Sin programar'
                          : '${fechaCortaNutricion(_p.proximaEvaluacion)}'
                                '${vencida ? ' · vencida' : ''}',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: vencida
                            ? AppColores.error
                            : AppColores.textoPrincipal,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.gestiona)
                _guardando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(
                        Icons.edit_calendar_rounded,
                        color: AppColores.textoSecundario,
                      ),
            ],
          ),
        ),
        const SizedBox(height: AppEspaciado.md),
        if (historial.where((e) => e.peso != null).length > 1) ...[
          TarjetaPlana(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Peso en el tiempo',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 140,
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: _PintorPeso([
                      for (final e in historial)
                        if (e.peso != null) e.peso!,
                    ], _p.pesoObjetivo),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppEspaciado.md),
        ],
        TituloSeccion(
          icono: Icons.history_rounded,
          titulo: 'Controles',
          detalle: '${historial.length} registrados',
        ),
        if (historial.isEmpty)
          const VacioApp(
            icono: Icons.monitor_weight_outlined,
            titulo: 'Sin controles',
            texto:
                'Registra el primer control o pide al socio que anote su '
                'peso en Mis medidas.',
          )
        else
          GrupoFilas(
            filas: [
              for (final e in historial.reversed)
                FilaApp(
                  inicio: IconoSuave(
                    e.borrable
                        ? Icons.assignment_rounded
                        : Icons.phone_android_rounded,
                    tamano: 40,
                  ),
                  titulo: [
                    if (e.peso != null) '${_num1(e.peso!)} kg',
                    if (e.grasaPct != null) '${_num1(e.grasaPct!)} % grasa',
                    if (e.masaMuscularKg != null)
                      '${_num1(e.masaMuscularKg!)} kg músculo',
                    if (e.cinturaCm != null)
                      'cintura ${_num1(e.cinturaCm!)} cm',
                  ].join(' · '),
                  subtitulo: [
                    fechaCortaNutricion(e.fecha),
                    e.borrable ? 'Control' : 'Desde la app',
                    ?e.observacion,
                  ].join(' · '),
                  fin: widget.gestiona && e.borrable
                      ? IconButton(
                          tooltip: 'Eliminar',
                          onPressed: _guardando ? null : () => _eliminar(e),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColores.error,
                          ),
                        )
                      : null,
                ),
            ],
          ),
      ],
    );
  }

  List<Widget> _metricas(List<EvaluacionNutricion> h) {
    double? primero(double? Function(EvaluacionNutricion) f) {
      for (final e in h) {
        if (f(e) != null) return f(e);
      }
      return null;
    }

    double? ultimo(double? Function(EvaluacionNutricion) f) {
      for (final e in h.reversed) {
        if (f(e) != null) return f(e);
      }
      return null;
    }

    double? delta(double? a, double? b) =>
        a != null && b != null && h.length > 1
        ? ((b - a) * 10).round() / 10
        : null;

    final pesoInicial = primero((e) => e.peso);
    final bajarPeso = _p.pesoObjetivo != null
        ? _p.pesoObjetivo! < (pesoInicial ?? 0)
        : _p.objetivo == 'perder';
    final peso = _p.peso ?? ultimo((e) => e.peso);
    final grasa = ultimo((e) => e.grasaPct);
    final masa = ultimo((e) => e.masaMuscularKg);
    final datos = [
      (
        'Peso',
        'kg',
        peso,
        delta(pesoInicial, peso),
        bajarPeso,
        ColorMacro.proteina,
      ),
      (
        '% Grasa',
        '%',
        grasa,
        delta(primero((e) => e.grasaPct), grasa),
        true,
        ColorMacro.kcal,
      ),
      (
        'Músculo',
        'kg',
        masa,
        delta(primero((e) => e.masaMuscularKg), masa),
        false,
        ColorMacro.carbohidrato,
      ),
    ];
    return [
      for (final (i, (nombre, unidad, valor, d, bajarBueno, color))
          in datos.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: TarjetaPlana(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  nombre,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  valor == null ? '—' : '${_num1(valor)} $unidad',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                if (d != null && d != 0)
                  Text(
                    '${d > 0 ? '+' : ''}${_num1(d)} $unidad',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: (d < 0) == bajarBueno
                          ? AppColores.exito
                          : AppColores.error,
                    ),
                  )
                else
                  const Text(
                    'sin cambio',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColores.textoSecundario,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ];
  }
}

/// Línea de los pesos con la meta punteada.
class _PintorPeso extends CustomPainter {
  final List<double> pesos;
  final double? meta;
  _PintorPeso(this.pesos, this.meta);

  @override
  void paint(Canvas canvas, Size size) {
    final valores = [...pesos, ?meta];
    var minimo = valores.reduce((a, b) => a < b ? a : b) - 1;
    var maximo = valores.reduce((a, b) => a > b ? a : b) + 1;
    if (maximo - minimo < 2) {
      minimo -= 1;
      maximo += 1;
    }
    double y(double v) =>
        size.height -
        14 -
        (v - minimo) / (maximo - minimo) * (size.height - 24);
    double x(int i) => pesos.length == 1
        ? size.width / 2
        : 8 + i * (size.width - 16) / (pesos.length - 1);

    if (meta != null) {
      final p = Paint()
        ..color = ColoresNutricion.meta
        ..strokeWidth = 1.2;
      for (double dx = 0; dx < size.width; dx += 8) {
        canvas.drawLine(Offset(dx, y(meta!)), Offset(dx + 4, y(meta!)), p);
      }
    }
    final linea = Paint()
      ..color = ColorMacro.proteina
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final path = Path();
    for (var i = 0; i < pesos.length; i++) {
      i == 0 ? path.moveTo(x(i), y(pesos[i])) : path.lineTo(x(i), y(pesos[i]));
    }
    canvas.drawPath(path, linea);
    final punto = Paint()..color = ColorMacro.proteina;
    for (var i = 0; i < pesos.length; i++) {
      canvas.drawCircle(Offset(x(i), y(pesos[i])), 3.5, punto);
    }
    // Primer y último valor.
    for (final i in {0, pesos.length - 1}) {
      final tp = TextPainter(
        text: TextSpan(
          text: _num1(pesos[i]),
          style: const TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: AppColores.textoSecundario,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final dx = (x(i) - tp.width / 2).clamp(0, size.width - tp.width);
      tp.paint(canvas, Offset(dx.toDouble(), y(pesos[i]) + 6));
    }
  }

  @override
  bool shouldRepaint(_PintorPeso old) => old.pesos != pesos || old.meta != meta;
}

/// "Nuevo control": fecha, medidas, observación y próxima evaluación.
class _HojaControl extends StatefulWidget {
  final PerfilNutricion perfil;
  const _HojaControl({required this.perfil});

  @override
  State<_HojaControl> createState() => _HojaControlState();
}

class _HojaControlState extends State<_HojaControl> {
  final _repo = RepositorioNutricion();
  DateTime _fecha = DateTime.now();
  DateTime? _proxima;
  late final _peso = TextEditingController(
    text: widget.perfil.peso == null ? '' : _num1(widget.perfil.peso!),
  );
  final _grasa = TextEditingController();
  final _masa = TextEditingController();
  final _cintura = TextEditingController();
  final _observacion = TextEditingController();
  bool _guardando = false;

  @override
  void dispose() {
    for (final c in [_peso, _grasa, _masa, _cintura, _observacion]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _n(TextEditingController c) =>
      double.tryParse(c.text.trim().replaceAll(',', '.'));

  Future<void> _guardar() async {
    final peso = _n(_peso);
    final grasa = _n(_grasa);
    final masa = _n(_masa);
    final cintura = _n(_cintura);
    if (peso == null && grasa == null && masa == null && cintura == null) {
      mostrarMensaje(
        context,
        'Escribe al menos el peso o una medida',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    if (peso != null && (peso < 20 || peso > 300)) {
      mostrarMensaje(
        context,
        'El peso debe estar entre 20 y 300 kg',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    if (grasa != null && (grasa < 2 || grasa > 70)) {
      mostrarMensaje(
        context,
        'El % de grasa debe estar entre 2 y 70',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    setState(() => _guardando = true);
    try {
      await _repo.guardarEvaluacion(
        widget.perfil.miembroId,
        fecha: isoFecha(_fecha),
        peso: peso,
        grasaPct: grasa,
        masaMuscularKg: masa,
        cinturaCm: cintura,
        observacion: _observacion.text.trim(),
      );
      if (_proxima != null) {
        await _repo.guardarSeguimiento(
          widget.perfil.miembroId,
          pesoObjetivo: widget.perfil.pesoObjetivo,
          proximaEvaluacion: isoFecha(_proxima!),
        );
      }
      if (!mounted) return;
      mostrarMensaje(
        context,
        _proxima == null
            ? 'Control registrado'
            : 'Control registrado y próxima evaluación programada',
        tipo: TipoMensaje.exito,
      );
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    }
  }

  Widget _campo(TextEditingController c, String etiqueta, String sufijo) =>
      TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
        ],
        decoration: InputDecoration(labelText: etiqueta, suffixText: sufijo),
      );

  Future<DateTime?> _elegirFecha(
    DateTime inicial,
    DateTime desde,
    DateTime hasta,
  ) => showDatePicker(
    context: context,
    initialDate: inicial,
    firstDate: desde,
    lastDate: hasta,
  );

  @override
  Widget build(BuildContext context) {
    final hoy = DateTime.now();
    return HojaModerna(
      icono: Icons.add_chart_rounded,
      titulo: 'Nuevo control',
      subtitulo: 'El peso también llega a Mis medidas del socio',
      alturaMaxima: 0.94,
      pie: BotonHoja(
        texto: 'Registrar control',
        icono: Icons.check_rounded,
        cargando: _guardando,
        onPressed: _guardar,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilaApp(
            inicio: const IconoSuave(Icons.today_rounded, tamano: 38),
            titulo: 'Fecha: ${fechaCortaNutricion(isoFecha(_fecha))}',
            fin: const Icon(Icons.edit_calendar_rounded),
            onTap: () async {
              final f = await _elegirFecha(
                _fecha,
                hoy.subtract(const Duration(days: 365)),
                hoy,
              );
              if (f != null) setState(() => _fecha = f);
            },
          ),
          const SizedBox(height: AppEspaciado.sm),
          Row(
            children: [
              Expanded(child: _campo(_peso, 'Peso', 'kg')),
              const SizedBox(width: 8),
              Expanded(child: _campo(_grasa, '% Grasa', '%')),
            ],
          ),
          const SizedBox(height: AppEspaciado.sm),
          Row(
            children: [
              Expanded(child: _campo(_masa, 'Masa muscular', 'kg')),
              const SizedBox(width: 8),
              Expanded(child: _campo(_cintura, 'Cintura', 'cm')),
            ],
          ),
          const SizedBox(height: AppEspaciado.sm),
          TextField(
            controller: _observacion,
            maxLength: 300,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(labelText: 'Observación'),
          ),
          FilaApp(
            inicio: const IconoSuave(Icons.event_rounded, tamano: 38),
            titulo: _proxima == null
                ? 'Programar la próxima evaluación'
                : 'Próxima: ${fechaCortaNutricion(isoFecha(_proxima!))}',
            subtitulo: 'Opcional',
            fin: _proxima == null
                ? const Icon(Icons.add_rounded)
                : IconButton(
                    onPressed: () => setState(() => _proxima = null),
                    icon: const Icon(Icons.close_rounded),
                  ),
            onTap: () async {
              final f = await _elegirFecha(
                hoy.add(const Duration(days: 30)),
                hoy,
                hoy.add(const Duration(days: 365)),
              );
              if (f != null) setState(() => _proxima = f);
            },
          ),
        ],
      ),
    );
  }
}
