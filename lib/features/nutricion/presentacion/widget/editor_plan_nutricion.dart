import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/screen/buscar_alimento_screen.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/hojas_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/vista_dia_nutricion.dart';

/// Comidas de un plan, como el EditorPlan del web: el mismo menú todos los
/// días o uno por día (con copiar a otros días), cada comida con su hora,
/// su nombre y sus alimentos, y el total del día contra las metas.
///
/// No guarda nada: cada cambio sale por [onCambio] y la pantalla decide.
class EditorPlanNutricion extends StatefulWidget {
  final PlanEditable plan;
  final ValueChanged<PlanEditable> onCambio;

  /// Metas del perfil del socio (kcal, proteina…); el plan puede fijar las
  /// suyas en config.metas.
  final Map<String, double>? metasPerfil;
  final bool editable;

  const EditorPlanNutricion({
    super.key,
    required this.plan,
    required this.onCambio,
    this.metasPerfil,
    this.editable = true,
  });

  @override
  State<EditorPlanNutricion> createState() => _EditorPlanNutricionState();
}

const _resumen = [
  Nutriente.kcal,
  Nutriente.proteina,
  Nutriente.carbohidrato,
  Nutriente.grasa,
  Nutriente.fibra,
];

class _EditorPlanNutricionState extends State<EditorPlanNutricion> {
  int _dia = diaDeSemana(DateTime.now());

  /// Lo elegido a mano; null = se deduce del plan.
  bool? _modoPorDia;
  List<ItemPlan>? _itemsVistos;

  PlanEditable get _plan => widget.plan;

  @override
  void didUpdateWidget(covariant EditorPlanNutricion old) {
    super.didUpdateWidget(old);
    // Otro plan (otro socio, recién generado…): vuelve a deducir el modo.
    if (!identical(old.plan.items, widget.plan.items) &&
        !identical(widget.plan.items, _itemsVistos)) {
      _modoPorDia = null;
    }
  }

  bool get _porDia => _modoPorDia ?? _plan.porDia;
  int? get _diaVista => _porDia ? _dia : null;

  void _cambiar(PlanEditable p, {bool? porDia}) {
    _itemsVistos = p.items;
    if (porDia != null) setState(() => _modoPorDia = porDia);
    widget.onCambio(p);
  }

  // ---- Metas ----------------------------------------------------------------

  Map<String, double> get _metas {
    final propias = _plan.config.metas;
    if (propias.values.any((v) => v > 0)) return propias;
    final m = {...?widget.metasPerfil};
    if ((_plan.kcalObjetivo ?? 0) > 0) m['kcal'] = _plan.kcalObjetivo!;
    return m;
  }

  bool get _metasPropias => _plan.config.metas.values.any((v) => v > 0);

  EstadoMeta _estado(String clave, Map<String, double> total) =>
      evaluarMeta(clave, total[clave] ?? 0, _metas[clave] ?? 0);

  ({String texto, Color color}) _veredicto(Map<String, double> total) {
    final conMeta = _resumen.where((n) => (_metas[n.clave] ?? 0) > 0);
    final mal = [
      for (final n in conMeta)
        if (_estado(n.clave, total).tono != TonoMeta.ok)
          (n, _estado(n.clave, total)),
    ];
    if (mal.isEmpty) return (texto: 'Llega a su meta', color: AppColores.exito);
    for (final (n, e) in mal) {
      if (n.clave == 'kcal') {
        return (
          texto: e.texto,
          color: e.tono == TonoMeta.pasa
              ? AppColores.error
              : AppColores.advertencia,
        );
      }
    }
    return (
      texto: mal.length == 1
          ? '${mal.first.$1.nombre}: ${mal.first.$2.texto.toLowerCase()}'
          : '${mal.length} metas sin cumplir',
      color: AppColores.advertencia,
    );
  }

  Color _colorTono(TonoMeta t) => switch (t) {
    TonoMeta.ok => AppColores.exito,
    TonoMeta.pasa => AppColores.error,
    TonoMeta.falta => AppColores.advertencia,
    TonoMeta.sinMeta => AppColores.textoSecundario,
  };

  Future<void> _editarMetas() async {
    final r = await mostrarHojaModerna<Map<String, double>>(
      context,
      builder: (_) => _HojaMetasPlan(metas: _metas, propias: _metasPropias),
    );
    if (r == null) return;
    _cambiar(_plan.copiar(config: _plan.config.copiar(metas: r)));
  }

  // ---- Modo y días ----------------------------------------------------------

  Future<void> _cambiarModo(bool porDia) async {
    if (porDia == _porDia) return;
    if (_plan.items.isNotEmpty) {
      final ok = await confirmarDialog(
        context,
        titulo: porDia ? 'Menú por día' : 'Mismo menú diario',
        mensaje: porDia
            ? 'El menú actual se copiará a los 7 días para que puedas cambiar '
                  'cada uno.'
            : 'Se usará el menú del ${diasSemana[_dia]!.toLowerCase()} para '
                  'todos los días y se borrarán los demás.',
        icono: porDia ? Icons.calendar_view_week_rounded : Icons.today_rounded,
        textoConfirmar: porDia ? 'Continuar' : 'Sí, usar ese menú',
        peligro: !porDia,
      );
      if (!ok) return;
    }
    _cambiar(
      porDia ? _plan.pasarAPorDia() : _plan.pasarATodos(_dia),
      porDia: porDia,
    );
  }

  Future<void> _copiarDia() async {
    final destinos = await mostrarHojaModerna<List<int>>(
      context,
      builder: (_) => _HojaCopiarDia(origen: _dia),
    );
    if (destinos == null || destinos.isEmpty || !mounted) return;
    final conMenu = destinos.where((d) => _plan.items.any((i) => i.dia == d));
    if (conMenu.isNotEmpty) {
      final ok = await confirmarDialog(
        context,
        titulo: 'Reemplazar menú',
        mensaje:
            'Se reemplazará el menú de ${conMenu.length} día(s) por el del '
            '${diasSemana[_dia]!.toLowerCase()}.',
        icono: Icons.copy_all_rounded,
        textoConfirmar: 'Sí, reemplazar',
        peligro: true,
      );
      if (!ok) return;
    }
    _cambiar(_plan.copiarDia(_dia, destinos));
    if (mounted) {
      mostrarMensaje(context, 'Menú copiado', tipo: TipoMensaje.exito);
    }
  }

  // ---- Comidas --------------------------------------------------------------

  Future<void> _agregarAlimento(TiempoComida t) async {
    final e = await Navigator.of(context).push<EleccionAlimento>(
      MaterialPageRoute(
        builder: (_) => BuscarAlimentoScreen(
          tiempo: t.clave,
          textoBoton: 'Agregar al plan',
          elegirTiempo: false,
          pregunta: '¿Qué lleva ${t.nombre.toLowerCase()}?',
        ),
      ),
    );
    if (e == null) return;
    _cambiar(
      _plan.agregar(
        ItemPlan(
          dia: _diaVista,
          tiempo: t.clave,
          cantidadG: e.gramos,
          alimento: e.alimento,
        ),
      ),
    );
  }

  Future<void> _editarCantidad(ItemPlan i) async {
    final e = await elegirCantidad(
      context,
      i.alimento,
      tiempo: i.tiempo,
      gramos: i.cantidadG,
      textoBoton: 'Listo',
      elegirTiempo: false,
    );
    if (e == null) return;
    _cambiar(_plan.reemplazar(i, i.copiar(cantidadG: e.gramos)));
  }

  Future<void> _cambiarHora(TiempoComida t) async {
    final partes = _plan.horaDe(t.clave).split(':');
    final h = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(partes.first) ?? 12,
        minute: partes.length > 1 ? int.tryParse(partes[1]) ?? 0 : 0,
      ),
    );
    if (h == null) return;
    _cambiar(
      _plan.cambiarHora(
        t.clave,
        '${h.hour.toString().padLeft(2, '0')}:'
        '${h.minute.toString().padLeft(2, '0')}',
      ),
    );
  }

  Future<void> _cambiarNombre(TiempoComida t) async {
    final c = TextEditingController(
      text: _plan.nombrePropio(t.clave, _diaVista) ?? '',
    );
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Nombre de ${t.nombre.toLowerCase()}'),
        content: TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Ej. Avena con plátano',
            helperText: 'Vacío = se usan los nombres de los alimentos',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Listo'),
          ),
        ],
      ),
    );
    c.dispose();
    if (r == null) return;
    _cambiar(_plan.cambiarNombre(t.clave, _diaVista, r));
  }

  Future<void> _quitarComida(TiempoComida t) async {
    final hay = _plan.vista(_diaVista).any((i) => i.tiempo == t.clave);
    if (hay) {
      final ok = await confirmarDialog(
        context,
        titulo: 'Quitar ${t.nombre.toLowerCase()}',
        mensaje: _porDia
            ? 'Se quitarán sus alimentos del ${diasSemana[_dia]!.toLowerCase()}.'
            : 'Se quitarán todos sus alimentos.',
        icono: Icons.delete_outline_rounded,
        textoConfirmar: 'Quitar',
        peligro: true,
      );
      if (!ok) return;
    }
    _cambiar(_plan.quitarComida(t.clave, _diaVista));
  }

  // ---- Vista ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final vista = _plan.vista(_diaVista);
    final total = totalItems(vista);
    final tiempos = _plan.tiempos(_diaVista);
    final libres = TiempoComida.plan.where((t) => !tiempos.contains(t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.editable) ...[
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ChipApp(
                    texto: 'Mismo menú diario',
                    icono: Icons.today_rounded,
                    activo: !_porDia,
                    onTap: () => _cambiarModo(false),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: ChipApp(
                    texto: 'Menú por día',
                    icono: Icons.calendar_view_week_rounded,
                    activo: _porDia,
                    onTap: () => _cambiarModo(true),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppEspaciado.sm + 4),
        ],
        if (_porDia) ...[
          _dias(),
          if (widget.editable)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _plan.items.any((i) => i.dia == _dia)
                    ? _copiarDia
                    : null,
                icon: const Icon(Icons.copy_all_rounded, size: 18),
                label: Text('Copiar el ${diasSemana[_dia]!.toLowerCase()} a…'),
              ),
            ),
          const SizedBox(height: AppEspaciado.xs),
        ],
        _tarjetaMetas(total),
        const SizedBox(height: AppEspaciado.md),
        if (tiempos.isEmpty)
          const VacioApp(
            icono: Icons.no_food_rounded,
            titulo: 'Sin comidas aún',
            texto: 'Agrega una comida abajo o genera la dieta.',
          ),
        for (final t in tiempos) ..._comida(t, vista),
        if (widget.editable && libres.isNotEmpty) ...[
          const Text(
            'AGREGAR COMIDA',
            style: TextStyle(
              fontSize: 11.5,
              letterSpacing: 1.2,
              fontWeight: FontWeight.w700,
              color: AppColores.textoSecundario,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final t in libres)
                ChipApp(
                  texto: t.nombre,
                  icono: t.icono,
                  activo: false,
                  onTap: () => _cambiar(_plan.agregarComida(t.clave)),
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _dias() {
    // Los 7 días a lo ancho: en un teléfono angosto no debe quedar ninguno
    // escondido.
    return Row(
      children: [
        for (var d = 1; d <= 7; d++) ...[
          if (d > 1) const SizedBox(width: 4),
          Expanded(child: _botonDia(d)),
        ],
      ],
    );
  }

  Widget _botonDia(int d) {
    final items = itemsDelDia(_plan.items, d);
    final kcal = totalItems(items)['kcal'] ?? 0;
    final tono = items.isEmpty
        ? TonoMeta.sinMeta
        : evaluarMeta('kcal', kcal, _metas['kcal'] ?? 0).tono;
    final activo = d == _dia;
    final hoy = d == diaDeSemana(DateTime.now());
    return InkWell(
      borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
      onTap: () => setState(() => _dia = d),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: activo ? AppColores.primario : AppColores.superficie,
          borderRadius: BorderRadius.circular(AppEspaciado.radioSm),
          border: Border.all(
            color: activo ? AppColores.primario : AppColores.borde,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              diaCorto(d),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: activo ? Colors.white : AppColores.textoPrincipal,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              items.isEmpty ? '—' : '${kcal.round()}',
              style: TextStyle(
                fontSize: 10.5,
                color: activo
                    ? Colors.white.withValues(alpha: 0.85)
                    : AppColores.textoSecundario,
              ),
            ),
            const SizedBox(height: 3),
            Container(
              width: hoy ? 14 : 6,
              height: 4,
              decoration: BoxDecoration(
                color: tono == TonoMeta.sinMeta
                    ? Colors.transparent
                    : _colorTono(tono),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaMetas(Map<String, double> total) {
    final hayMetas = _resumen.any((n) => (_metas[n.clave] ?? 0) > 0);
    final v = _veredicto(total);
    final reparto = repartoMacros(total);
    return TarjetaPlana(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _porDia
                      ? 'Total del ${diasSemana[_dia]!.toLowerCase()}'
                      : 'Total del día',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: AppColores.textoPrincipal,
                  ),
                ),
              ),
              if (hayMetas)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: v.color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    v.texto,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: v.color,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          for (final n in _resumen) ...[
            _filaMeta(n, total[n.clave] ?? 0),
            const SizedBox(height: 9),
          ],
          // Reparto de las calorías entre los macros.
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 8,
              child: Row(
                children: [
                  for (final (k, p) in [
                    ('proteina', reparto.proteina),
                    ('carbohidrato', reparto.carbohidrato),
                    ('grasa', reparto.grasa),
                  ])
                    if (p > 0)
                      Expanded(
                        flex: p,
                        child: Container(color: ColorMacro.de(k)),
                      ),
                  if (reparto.proteina + reparto.grasa + reparto.carbohidrato ==
                      0)
                    Expanded(child: Container(color: AppColores.borde)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Proteínas ${reparto.proteina} % · Carbohidratos '
            '${reparto.carbohidrato} % · Grasas ${reparto.grasa} %',
            style: const TextStyle(
              fontSize: 11.5,
              color: AppColores.textoSecundario,
            ),
          ),
          if (widget.editable) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: _editarMetas,
                icon: const Icon(Icons.tune_rounded, size: 18),
                label: Text(
                  _metasPropias ? 'Metas propias del plan' : 'Fijar metas',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _filaMeta(Nutriente n, double valor) {
    final meta = _metas[n.clave] ?? 0;
    final e = evaluarMeta(n.clave, valor, meta);
    final color = ColorMacro.de(n.clave);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                n.nombre,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColores.textoPrincipal,
                ),
              ),
            ),
            Text(
              meta > 0
                  ? '${valor.round()} / ${meta.round()} ${n.unidad}'
                  : '${valor.round()} ${n.unidad}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColores.textoPrincipal,
              ),
            ),
          ],
        ),
        if (meta > 0) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: e.ratio.clamp(0, 1).toDouble(),
                    minHeight: 6,
                    color: color,
                    backgroundColor: color.withValues(alpha: 0.12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 92,
                child: Text(
                  e.texto,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: _colorTono(e.tono),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }

  List<Widget> _comida(TiempoComida t, List<ItemPlan> vista) {
    final items = vista.where((i) => i.tiempo == t.clave).toList();
    final total = totalItems(items);
    final hora = _plan.horaDe(t.clave);
    return [
      PortadaNutricion(
        foto: FotosNutricion.de(t.clave),
        icono: t.icono,
        chip: hora.isEmpty ? t.nombre : '$hora · ${t.nombre}',
        alto: 140,
        titulo: _plan.nombreComida(t.clave, _diaVista),
        detalle: items.isEmpty
            ? 'Toca "Agregar" para sumar alimentos'
            : '${total['kcal']!.round()} kcal · P ${total['proteina']!.round()} g'
                  ' · C ${total['carbohidrato']!.round()} g'
                  ' · G ${total['grasa']!.round()} g',
        accion: widget.editable
            ? BotonFoto('Agregar', onTap: () => _agregarAlimento(t))
            : null,
      ),
      if (widget.editable)
        Wrap(
          alignment: WrapAlignment.end,
          children: [
            TextButton.icon(
              onPressed: () => _cambiarHora(t),
              icon: const Icon(Icons.schedule_rounded, size: 17),
              label: const Text('Hora'),
            ),
            TextButton.icon(
              onPressed: () => _cambiarNombre(t),
              icon: const Icon(Icons.edit_rounded, size: 17),
              label: const Text('Nombre'),
            ),
            TextButton.icon(
              onPressed: () => _quitarComida(t),
              style: TextButton.styleFrom(foregroundColor: AppColores.error),
              icon: const Icon(Icons.delete_outline_rounded, size: 17),
              label: const Text('Quitar'),
            ),
          ],
        )
      else
        const SizedBox(height: AppEspaciado.sm),
      for (final i in items) ...[
        TarjetaAlimento(
          alimento: i.alimento,
          gramos: i.cantidadG,
          nota: _porDia && i.dia == null ? 'Todos los días' : null,
          onTap: widget.editable ? () => _editarCantidad(i) : null,
          fin: widget.editable
              ? InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _cambiar(_plan.quitar(i)),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: AppColores.error,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: AppEspaciado.sm + 2),
      ],
      const SizedBox(height: AppEspaciado.md),
    ];
  }
}

/// Días a los que se copia el menú del día [origen].
class _HojaCopiarDia extends StatefulWidget {
  final int origen;
  const _HojaCopiarDia({required this.origen});

  @override
  State<_HojaCopiarDia> createState() => _HojaCopiarDiaState();
}

class _HojaCopiarDiaState extends State<_HojaCopiarDia> {
  final _elegidos = <int>{};

  @override
  Widget build(BuildContext context) {
    final otros = [
      for (final d in diasSemana.keys)
        if (d != widget.origen) d,
    ];
    final todos = _elegidos.length == otros.length;
    return HojaModerna(
      icono: Icons.copy_all_rounded,
      titulo: 'Copiar el ${diasSemana[widget.origen]!.toLowerCase()}',
      subtitulo: 'Su menú reemplaza el de los días que elijas',
      pie: BotonHoja(
        texto: _elegidos.isEmpty
            ? 'Elige los días'
            : 'Copiar a ${_elegidos.length} día(s)',
        icono: Icons.check_rounded,
        onPressed: _elegidos.isEmpty
            ? null
            : () => Navigator.pop(context, _elegidos.toList()..sort()),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ChipApp(
            texto: 'Toda la semana',
            icono: Icons.date_range_rounded,
            activo: todos,
            onTap: () => setState(() {
              todos ? _elegidos.clear() : _elegidos.addAll(otros);
            }),
          ),
          const SizedBox(height: AppEspaciado.sm),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in otros)
                ChipApp(
                  texto: diasSemana[d]!,
                  activo: _elegidos.contains(d),
                  onTap: () => setState(() {
                    _elegidos.contains(d)
                        ? _elegidos.remove(d)
                        : _elegidos.add(d);
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Metas propias del plan (config.metas). Vacías = las del perfil.
class _HojaMetasPlan extends StatefulWidget {
  final Map<String, double> metas;
  final bool propias;
  const _HojaMetasPlan({required this.metas, required this.propias});

  @override
  State<_HojaMetasPlan> createState() => _HojaMetasPlanState();
}

class _HojaMetasPlanState extends State<_HojaMetasPlan> {
  late final _campos = {
    for (final n in _resumen)
      n.clave: TextEditingController(
        text: (widget.metas[n.clave] ?? 0) > 0
            ? '${widget.metas[n.clave]!.round()}'
            : '',
      ),
  };

  @override
  void dispose() {
    for (final c in _campos.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return HojaModerna(
      icono: Icons.flag_rounded,
      titulo: 'Metas del plan',
      subtitulo: 'Lo que debe sumar cada día. Solo para este plan.',
      pie: BotonHoja(
        texto: 'Usar estas metas',
        icono: Icons.check_rounded,
        onPressed: () => Navigator.pop(context, {
          for (final e in _campos.entries)
            if ((int.tryParse(e.value.text.trim()) ?? 0) > 0)
              e.key: int.parse(e.value.text.trim()).toDouble(),
        }),
      ),
      child: Column(
        children: [
          for (final n in _resumen) ...[
            TextField(
              controller: _campos[n.clave],
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: n.nombre,
                suffixText: n.unidad,
                prefixIcon: Icon(
                  Icons.circle,
                  size: 12,
                  color: ColorMacro.de(n.clave),
                ),
              ),
            ),
            const SizedBox(height: AppEspaciado.sm),
          ],
          if (widget.propias)
            TextButton.icon(
              onPressed: () => Navigator.pop(context, <String, double>{}),
              icon: const Icon(Icons.restore_rounded),
              label: const Text('Usar las del perfil'),
            ),
        ],
      ),
    );
  }
}
