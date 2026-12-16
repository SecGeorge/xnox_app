import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/editor_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/hojas_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

/// Plan general (PlanGeneral.vue): una dieta modelo que se copia a varios
/// socios. [planId] 0 = nuevo (abre el generador al entrar).
/// Devuelve true si se guardó, asignó o eliminó algo.
class PlanGeneralScreen extends StatefulWidget {
  final int planId;
  final List<SocioNutricion> socios;

  /// Sin `mobile_nutricion_gestion` solo se ve.
  final bool editable;

  const PlanGeneralScreen({
    super.key,
    this.planId = 0,
    this.socios = const [],
    this.editable = true,
  });

  @override
  State<PlanGeneralScreen> createState() => _PlanGeneralScreenState();
}

class _PlanGeneralScreenState extends State<PlanGeneralScreen> {
  final _repo = RepositorioNutricion();
  final _nombre = TextEditingController();
  final _notas = TextEditingController();
  final _kcal = TextEditingController();
  late int _planId = widget.planId;
  PlanEditable _plan = const PlanEditable(
    objetivo: 'perder',
    duracionSemanas: 4,
  );
  Map<String, double>? _metasGeneradas;
  bool _cargando = false;
  bool _guardando = false;
  bool _sinGuardar = false;
  bool _cambioAlgo = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (_planId > 0) {
      _cargar();
    } else if (widget.editable) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _generar());
    }
  }

  @override
  void dispose() {
    _nombre.dispose();
    _notas.dispose();
    _kcal.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final p = await _repo.planGeneral(_planId);
      if (!mounted) return;
      setState(() {
        _ponerPlan(PlanEditable.desdePlan(p));
        _cargando = false;
        _sinGuardar = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  void _ponerPlan(PlanEditable p) {
    _plan = p;
    _nombre.text = p.nombre;
    _notas.text = p.notas;
    _kcal.text = p.kcalObjetivo == null ? '' : '${p.kcalObjetivo!.round()}';
  }

  /// El plan con lo escrito en los campos.
  PlanEditable get _actual => _plan.copiar(
    nombre: _nombre.text,
    notas: _notas.text,
    kcalObjetivo: () => double.tryParse(_kcal.text.trim()),
  );

  void _marcar() {
    if (!_sinGuardar) setState(() => _sinGuardar = true);
  }

  Future<void> _generar() async {
    final p = _actual;
    final d = await generarDieta(
      context,
      objetivo: p.objetivo ?? 'perder',
      kcal: p.kcalObjetivo,
      preferencias: p.config.preferencias,
    );
    if (d == null || !mounted) return;
    if (p.items.isNotEmpty) {
      final ok = await confirmarDialog(
        context,
        titulo: 'Reemplazar comidas',
        mensaje: 'La dieta generada reemplazará las comidas actuales.',
        icono: Icons.auto_awesome_rounded,
        textoConfirmar: 'Sí, reemplazar',
      );
      if (!ok) return;
    }
    setState(() {
      _ponerPlan(p.conGenerada(d));
      _metasGeneradas = d.metas;
      _sinGuardar = true;
    });
    if (mounted) {
      mostrarMensaje(
        context,
        'Dieta generada: revísala y ajusta lo que quieras',
        tipo: TipoMensaje.exito,
      );
    }
  }

  Future<void> _guardar() async {
    final p = _actual;
    final error = p.validar(pideNombre: true);
    if (error != null) {
      mostrarMensaje(context, error, tipo: TipoMensaje.advertencia);
      return;
    }
    setState(() => _guardando = true);
    try {
      final id = await _repo.guardarPlanGeneral(_planId, p);
      if (!mounted) return;
      _cambioAlgo = true;
      setState(() {
        _planId = id;
        _plan = p;
        _sinGuardar = false;
        _guardando = false;
      });
      mostrarMensaje(
        context,
        'Plan guardado: ya puedes asignarlo a tus socios',
        tipo: TipoMensaje.exito,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    }
  }

  Future<void> _asignar() async {
    final total = _plan.totalPromedio;
    final msg = await asignarPlanGeneral(
      context,
      plan: PlanGeneralResumen(
        id: _planId,
        nombre: _plan.nombre,
        kcal: total['kcal'] ?? 0,
      ),
      conocidos: widget.socios,
    );
    if (msg == null || !mounted) return;
    _cambioAlgo = true;
    mostrarMensaje(context, msg, tipo: TipoMensaje.exito);
  }

  Future<void> _eliminar() async {
    final ok = await confirmarDialog(
      context,
      titulo: '¿Eliminar «${_plan.nombre}»?',
      mensaje: 'Los socios que ya lo tienen asignado lo conservan.',
      icono: Icons.delete_outline_rounded,
      textoConfirmar: 'Sí, eliminar',
      peligro: true,
    );
    if (!ok) return;
    setState(() => _guardando = true);
    try {
      await _repo.eliminarPlanGeneral(_planId);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    }
  }

  Future<void> _salir() async {
    if (_sinGuardar) {
      final ok = await confirmarDialog(
        context,
        titulo: '¿Salir sin guardar?',
        mensaje: 'Hay cambios sin guardar y se perderán.',
        icono: Icons.warning_amber_rounded,
        textoConfirmar: 'Sí, salir',
        peligro: true,
      );
      if (!ok) return;
    }
    if (mounted) Navigator.pop(context, _cambioAlgo);
  }

  @override
  Widget build(BuildContext context) {
    final objetivo = ObjetivoPlan.de(_plan.objetivo);
    final total = _plan.totalPromedio;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (hizo, _) {
        if (!hizo) _salir();
      },
      child: PantallaApp(
        espacioAbajo: AppEspaciado.lg,
        pie: _cargando || _error != null || !widget.editable
            ? null
            : PieBoton(
                texto: _sinGuardar || _planId == 0
                    ? 'Guardar plan'
                    : 'Plan guardado',
                icono: Icons.save_rounded,
                cargando: _guardando,
                onPressed: _sinGuardar || _planId == 0 ? _guardar : null,
              ),
        children: [
          CabeceraApp(
            titulo: _planId == 0 ? 'Nuevo plan general' : 'Plan general',
            subtitulo: 'Dieta modelo para asignar a varios socios',
            acciones: [
              if (_planId > 0 && !_cargando && widget.editable)
                BotonRedondo(
                  icono: Icons.delete_outline_rounded,
                  tooltip: 'Eliminar plan',
                  onTap: _guardando ? null : _eliminar,
                ),
            ],
          ),
          const SizedBox(height: AppEspaciado.md),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            VacioApp(
              icono: Icons.cloud_off_rounded,
              titulo: 'No se pudo cargar',
              texto: _error,
              accion: TextButton(
                onPressed: _cargar,
                child: const Text('Reintentar'),
              ),
            )
          else ...[
            PortadaNutricion(
              foto: FotosNutricion.mesa,
              icono: objetivo?.icono ?? Icons.restaurant_menu_rounded,
              chip: objetivo?.texto ?? 'Plan general',
              alto: 150,
              titulo: _plan.items.isEmpty
                  ? 'Sin comidas aún'
                  : '${(total['kcal'] ?? 0).round()} kcal al día',
              detalle: _plan.items.isEmpty
                  ? 'Genera la dieta o agrega las comidas a mano'
                  : 'P ${(total['proteina'] ?? 0).round()} g · '
                        'C ${(total['carbohidrato'] ?? 0).round()} g · '
                        'G ${(total['grasa'] ?? 0).round()} g',
              accion: !widget.editable
                  ? null
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        BotonFoto(
                          'Generar dieta',
                          icono: Icons.auto_awesome_rounded,
                          onTap: _generar,
                        ),
                        if (_planId > 0 && !_sinGuardar)
                          BotonFoto(
                            'Asignar',
                            icono: Icons.group_add_rounded,
                            onTap: _asignar,
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: AppEspaciado.md),
            TextField(
              controller: _nombre,
              readOnly: !widget.editable,
              onChanged: (_) => _marcar(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Nombre del plan',
                hintText: 'Ej. Bajar de peso 1800 kcal',
              ),
            ),
            const SizedBox(height: AppEspaciado.sm),
            DropdownButtonFormField<String>(
              key: ValueKey('obj-${objetivo?.valor}'),
              initialValue: objetivo?.valor,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Objetivo'),
              items: [
                for (final o in ObjetivoPlan.todos)
                  DropdownMenuItem(value: o.valor, child: Text(o.texto)),
              ],
              onChanged: !widget.editable
                  ? null
                  : (v) {
                      setState(() => _plan = _actual.copiar(objetivo: () => v));
                      _marcar();
                    },
            ),
            const SizedBox(height: AppEspaciado.sm),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _kcal,
                    readOnly: !widget.editable,
                    onChanged: (_) {
                      setState(() => _plan = _actual);
                      _marcar();
                    },
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'Calorías / día',
                      suffixText: 'kcal',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('dur-${_plan.duracionSemanas}'),
                    initialValue: _plan.duracionSemanas,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Duración'),
                    items: [
                      for (final s in {
                        ...duracionesSemanas,
                        ?_plan.duracionSemanas,
                      })
                        DropdownMenuItem(
                          value: s,
                          child: Text('$s semana${s == 1 ? '' : 's'}'),
                        ),
                    ],
                    onChanged: !widget.editable
                        ? null
                        : (v) {
                            setState(
                              () => _plan = _actual.copiar(
                                duracionSemanas: () => v,
                              ),
                            );
                            _marcar();
                          },
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppEspaciado.sm),
            TextField(
              controller: _notas,
              readOnly: !widget.editable,
              maxLines: 2,
              onChanged: (_) => _marcar(),
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Indicaciones',
                hintText: 'Ej. Tomar 2 L de agua, evitar frituras',
              ),
            ),
            const SizedBox(height: AppEspaciado.lg),
            EditorPlanNutricion(
              editable: widget.editable,
              plan: _plan,
              metasPerfil:
                  _metasGeneradas ??
                  ((_plan.kcalObjetivo ?? 0) > 0
                      ? {'kcal': _plan.kcalObjetivo!}
                      : null),
              onCambio: (p) {
                setState(
                  () => _plan = p.copiar(
                    nombre: _nombre.text,
                    notas: _notas.text,
                  ),
                );
                _marcar();
              },
            ),
          ],
        ],
      ),
    );
  }
}
