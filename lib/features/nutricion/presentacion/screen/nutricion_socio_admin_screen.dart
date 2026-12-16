import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:xnox_app/core/database/empresa_dao.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/controlador/controlador_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/editor_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/hojas_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/perfil_metas_socio.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/seguimiento_nutricion_socio.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/vista_dia_nutricion.dart';

/// Ficha de nutrición de un socio para el personal, como NutricionSocio.vue:
/// plan alimenticio (por día, generado o desde un plan general), seguimiento
/// con controles, lo que come y su perfil con las metas. Editar pide
/// `mobile_nutricion_gestion`.
class NutricionSocioAdminScreen extends StatefulWidget {
  final int miembroId;
  final String nombre;

  const NutricionSocioAdminScreen({
    super.key,
    required this.miembroId,
    required this.nombre,
  });

  @override
  State<NutricionSocioAdminScreen> createState() =>
      _NutricionSocioAdminScreenState();
}

class _NutricionSocioAdminScreenState extends State<NutricionSocioAdminScreen> {
  final _repo = RepositorioNutricion();
  ResumenNutricion? _resumen;
  String? _error;
  bool _cargando = true;
  bool _guardando = false;
  bool _gestiona = false;
  int _pestana = 0;

  // Lo que come
  DateTime _dia = DateTime.now();
  int _rango = 7;

  // Plan
  PlanEditable _plan = const PlanEditable();
  bool _sinGuardar = false;
  final _nombrePlan = TextEditingController();
  final _notasPlan = TextEditingController();
  final _kcalPlan = TextEditingController();

  @override
  void initState() {
    super.initState();
    Permisos.cargar().then((p) {
      if (!mounted) return;
      setState(() => _gestiona = p.tiene(PermisosMovil.nutricionGestion));
    });
    _cargar();
  }

  @override
  void dispose() {
    _nombrePlan.dispose();
    _notasPlan.dispose();
    _kcalPlan.dispose();
    super.dispose();
  }

  Future<void> _cargar({bool conservarPlan = false}) async {
    setState(() {
      _cargando = _resumen == null;
      _error = null;
    });
    try {
      final r = await _repo.resumen(
        miembroId: widget.miembroId,
        desde: ControladorNutricion.desde,
        hasta: DateTime.now(),
        conDias: true,
      );
      if (!mounted) return;
      setState(() {
        _resumen = r;
        _cargando = false;
        if (!conservarPlan || !_sinGuardar) _copiarPlan(r);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  void _copiarPlan(ResumenNutricion r) {
    final p = r.plan;
    _ponerPlan(
      p == null
          ? PlanEditable(
              nombre: 'Plan de alimentación',
              objetivo: ObjetivoPlan.desdePerfil(r.perfil.objetivo),
              duracionSemanas: 4,
              fechaInicio: isoFecha(DateTime.now()),
            )
          : PlanEditable.desdePlan(p),
    );
    _sinGuardar = false;
  }

  void _ponerPlan(PlanEditable p) {
    _plan = p;
    _nombrePlan.text = p.nombre;
    _notasPlan.text = p.notas;
    _kcalPlan.text = p.kcalObjetivo == null ? '' : '${p.kcalObjetivo!.round()}';
  }

  PlanEditable get _planActual => _plan.copiar(
    nombre: _nombrePlan.text,
    notas: _notasPlan.text,
    kcalObjetivo: () => double.tryParse(_kcalPlan.text.trim()),
  );

  void _marcar() {
    if (!_sinGuardar) setState(() => _sinGuardar = true);
  }

  Future<void> _accion(Future<void> Function() f, String ok) async {
    setState(() => _guardando = true);
    try {
      await f();
      if (!mounted) return;
      mostrarMensaje(context, ok, tipo: TipoMensaje.exito);
      _sinGuardar = false;
      await _cargar();
    } catch (e) {
      if (!mounted) return;
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  // ---- Plan ----------------------------------------------------------------

  Map<String, double> get _metasPerfil => {
    for (final k in ['kcal', 'proteina', 'carbohidrato', 'grasa', 'fibra'])
      if (_resumen?.meta(k) case final m? when m.cantidad > 0) k: m.cantidad,
  };

  Future<void> _generar() async {
    final r = _resumen!;
    final p = _planActual;
    final d = await generarDieta(
      context,
      objetivo: p.objetivo ?? ObjetivoPlan.desdePerfil(r.perfil.objetivo),
      perfil: PerfilGenerador.de(r.perfil),
      kcal: p.kcalObjetivo,
      preferencias: p.config.preferencias,
      deSocio: true,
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
      _sinGuardar = true;
    });
    if (mounted) {
      mostrarMensaje(
        context,
        'Dieta generada: revísala y guarda para publicarla',
        tipo: TipoMensaje.exito,
      );
    }
  }

  Future<void> _usarPlanGeneral() async {
    List<PlanGeneralResumen> planes;
    try {
      planes = await _repo.planesGenerales();
    } catch (e) {
      if (mounted) mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
      return;
    }
    if (!mounted) return;
    final elegido = await elegirPlanGeneral(context, planes);
    if (elegido == null || !mounted) return;
    if (_resumen?.plan != null || _plan.items.isNotEmpty) {
      final ok = await confirmarDialog(
        context,
        titulo: 'Usar «${elegido.nombre}»',
        mensaje: 'Reemplazará el plan actual de ${widget.nombre}.',
        icono: Icons.library_books_rounded,
        textoConfirmar: 'Sí, usarlo',
      );
      if (!ok) return;
    }
    _accion(
      () => _repo.asignarPlanGeneral(elegido.id, [widget.miembroId]),
      'Plan «${elegido.nombre}» asignado',
    );
  }

  void _guardarPlan() {
    final p = _planActual;
    final error = p.validar();
    if (error != null) {
      mostrarMensaje(context, error, tipo: TipoMensaje.advertencia);
      return;
    }
    _accion(
      () => _repo.guardarPlan(widget.miembroId, p),
      'Plan guardado: el socio ya lo ve en su app',
    );
  }

  Future<void> _quitarPlan() async {
    final ok = await confirmarDialog(
      context,
      titulo: '¿Quitar el plan de comidas?',
      mensaje: 'El socio dejará de ver su plan en la app.',
      icono: Icons.delete_outline_rounded,
      textoConfirmar: 'Sí, quitar',
      peligro: true,
    );
    if (ok) _accion(() => _repo.eliminarPlan(widget.miembroId), 'Plan quitado');
  }

  Future<void> _compartir() async {
    final tel = telefonoWhatsApp(_resumen?.perfil.telefono);
    if (tel == null) {
      mostrarMensaje(
        context,
        'El socio no tiene un teléfono válido',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    final empresa = await EmpresaDao.instancia.activa();
    final texto = _plan.mensajeWhatsApp(
      nombreSocio: widget.nombre,
      gimnasio: (empresa?.nombre ?? '').trim().isEmpty
          ? 'tu gimnasio'
          : empresa!.nombre.trim(),
      dia: diaDeSemana(DateTime.now()),
    );
    var ok = false;
    try {
      ok = await launchUrl(
        Uri.parse('https://wa.me/$tel?text=${Uri.encodeComponent(texto)}'),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!ok && mounted) {
      mostrarMensaje(
        context,
        'No se pudo abrir WhatsApp',
        tipo: TipoMensaje.error,
      );
    }
  }

  Future<void> _elegirInicio() async {
    final hoy = DateTime.now();
    final actual = DateTime.tryParse(_plan.fechaInicio ?? '') ?? hoy;
    final f = await showDatePicker(
      context: context,
      initialDate: actual,
      firstDate: hoy.subtract(const Duration(days: 365)),
      lastDate: hoy.add(const Duration(days: 365)),
      helpText: 'Inicio del plan',
    );
    if (f == null) return;
    setState(() => _plan = _planActual.copiar(fechaInicio: () => isoFecha(f)));
    _marcar();
  }

  /// "Del 01/12/2026 al 28/12/2026".
  String? get _periodo {
    final inicio = DateTime.tryParse(_plan.fechaInicio ?? '');
    final semanas = _plan.duracionSemanas;
    if (inicio == null || semanas == null) return null;
    final fin = inicio.add(Duration(days: semanas * 7 - 1));
    return 'Del ${fechaCortaNutricion(isoFecha(inicio))} al '
        '${fechaCortaNutricion(isoFecha(fin))}';
  }

  // ---- Vista ---------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final r = _resumen;
    return PopScope(
      canPop: !_sinGuardar,
      onPopInvokedWithResult: (hizo, _) async {
        if (hizo) return;
        final ok = await confirmarDialog(
          context,
          titulo: '¿Salir sin guardar?',
          mensaje: 'El plan tiene cambios sin guardar y se perderán.',
          icono: Icons.warning_amber_rounded,
          textoConfirmar: 'Sí, salir',
          peligro: true,
        );
        if (ok && context.mounted) {
          setState(() => _sinGuardar = false);
          Navigator.of(context).pop();
        }
      },
      child: PantallaApp(
        onRefresh: () => _cargar(conservarPlan: true),
        espacioAbajo: AppEspaciado.lg,
        pie: _pie(),
        children: [
          CabeceraApp(titulo: widget.nombre, subtitulo: 'Nutrición del socio'),
          const SizedBox(height: AppEspaciado.md),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 80),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (r == null)
            VacioApp(
              icono: Icons.cloud_off_rounded,
              titulo: 'No se pudo cargar',
              texto: _error,
            )
          else ...[
            _ficha(r),
            const SizedBox(height: AppEspaciado.md),
            PestanasApp(
              textos: const ['Plan', 'Seguimiento', 'Comidas', 'Perfil'],
              activa: _pestana,
              onCambio: (i) => setState(() => _pestana = i),
            ),
            const SizedBox(height: AppEspaciado.md),
            ...switch (_pestana) {
              0 => _pestanaPlan(r),
              1 => [
                SeguimientoNutricionSocio(
                  resumen: r,
                  gestiona: _gestiona,
                  onCambio: () => _cargar(conservarPlan: true),
                ),
              ],
              2 => _loQueCome(r),
              _ => [
                PerfilMetasSocio(
                  resumen: r,
                  gestiona: _gestiona,
                  onGuardado: () => _cargar(conservarPlan: true),
                ),
              ],
            },
          ],
        ],
      ),
    );
  }

  Widget? _pie() {
    if (!_gestiona || _resumen == null || _pestana != 0) return null;
    return PieBoton(
      texto: _sinGuardar || _resumen!.plan == null
          ? 'Guardar y publicar'
          : 'Plan publicado',
      icono: Icons.publish_rounded,
      cargando: _guardando,
      onPressed: _sinGuardar || _resumen!.plan == null ? _guardarPlan : null,
    );
  }

  Widget _ficha(ResumenNutricion r) {
    final p = r.perfil;
    final objetivo = ObjetivoPlan.de(
      r.plan?.objetivo ?? ObjetivoPlan.desdePerfil(p.objetivo),
    );
    return PortadaNutricion(
      foto: FotosNutricion.mesa,
      icono: objetivo?.icono ?? Icons.restaurant_rounded,
      chip: objetivo?.texto ?? 'Nutrición',
      alto: 150,
      titulo: [
        if (p.peso != null)
          p.pesoObjetivo == null
              ? '${p.peso} kg'
              : '${p.peso} → ${p.pesoObjetivo} kg',
        if (p.alturaCm != null) '${p.alturaCm!.round()} cm',
      ].join(' · ').ifEmpty('Sin peso ni estatura'),
      detalle: [
        if (p.edad != null) '${p.edad} años',
        if (p.imc != null) 'IMC ${p.imc} (${p.categoriaImc})',
        if (p.codigo != null) 'DNI ${p.codigo}',
      ].join(' · '),
      pie: [
        DatoPie(
          icono: Icons.local_fire_department_rounded,
          valor: '${r.racha.actual} días',
          pie: 'racha · récord ${r.racha.mejor}',
        ),
        if (p.grasaPct != null)
          DatoPie(
            icono: Icons.water_drop_rounded,
            valor: '${p.grasaPct} %',
            pie: 'grasa',
          ),
      ],
    );
  }

  List<Widget> _pestanaPlan(ResumenNutricion r) {
    final guardado = r.plan;
    final objetivo = ObjetivoPlan.de(_plan.objetivo);
    final puedeCompartir =
        guardado != null &&
        !_sinGuardar &&
        telefonoWhatsApp(r.perfil.telefono) != null;
    if (!_gestiona && guardado == null) {
      return const [
        VacioApp(
          icono: Icons.no_food_rounded,
          titulo: 'Sin plan asignado',
          texto: 'No tienes permiso para asignar planes.',
        ),
      ];
    }
    return [
      if (_gestiona) ...[
        Row(
          children: [
            Expanded(
              child: _BotonAccion(
                icono: Icons.library_books_rounded,
                texto: 'Usar plan general',
                onTap: _guardando ? null : _usarPlanGeneral,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _BotonAccion(
                icono: Icons.auto_awesome_rounded,
                texto: 'Generar dieta',
                onTap: _guardando ? null : _generar,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppEspaciado.md),
      ],
      if (guardado?.origenNombre != null) ...[
        Text(
          'Copiado del plan general «${guardado?.origenNombre}»',
          style: const TextStyle(
            fontSize: 12.5,
            color: AppColores.textoSecundario,
          ),
        ),
        const SizedBox(height: AppEspaciado.sm),
      ],
      if (_sinGuardar) ...[
        TarjetaPlana(
          color: AppColores.advertencia.withValues(alpha: 0.08),
          colorBorde: AppColores.advertencia.withValues(alpha: 0.4),
          padding: const EdgeInsets.all(12),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppColores.advertencia),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cambios sin guardar: el socio aún ve el plan anterior.',
                  style: TextStyle(fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppEspaciado.md),
      ],
      TextField(
        controller: _nombrePlan,
        readOnly: !_gestiona,
        onChanged: (_) => _marcar(),
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nombre del plan'),
      ),
      const SizedBox(height: AppEspaciado.sm),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey('obj-${objetivo?.valor}'),
              initialValue: objetivo?.valor,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Objetivo'),
              items: [
                for (final o in ObjetivoPlan.todos)
                  DropdownMenuItem(value: o.valor, child: Text(o.texto)),
              ],
              onChanged: _gestiona
                  ? (v) {
                      setState(
                        () => _plan = _planActual.copiar(objetivo: () => v),
                      );
                      _marcar();
                    }
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 120,
            child: TextField(
              controller: _kcalPlan,
              readOnly: !_gestiona,
              onChanged: (_) {
                setState(() => _plan = _planActual);
                _marcar();
              },
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'kcal / día'),
            ),
          ),
        ],
      ),
      const SizedBox(height: AppEspaciado.sm),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<int>(
              key: ValueKey('dur-${_plan.duracionSemanas}'),
              initialValue: _plan.duracionSemanas,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Duración'),
              items: [
                for (final s in {...duracionesSemanas, ?_plan.duracionSemanas})
                  DropdownMenuItem(
                    value: s,
                    child: Text('$s semana${s == 1 ? '' : 's'}'),
                  ),
              ],
              onChanged: _gestiona
                  ? (v) {
                      setState(
                        () => _plan = _planActual.copiar(
                          duracionSemanas: () => v,
                        ),
                      );
                      _marcar();
                    }
                  : null,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: InkWell(
              onTap: _gestiona ? _elegirInicio : null,
              child: InputDecorator(
                decoration: const InputDecoration(labelText: 'Inicio'),
                child: Text(fechaCortaNutricion(_plan.fechaInicio)),
              ),
            ),
          ),
        ],
      ),
      if (_periodo != null) ...[
        const SizedBox(height: 4),
        Text(
          _periodo!,
          style: const TextStyle(
            fontSize: 12,
            color: AppColores.textoSecundario,
          ),
        ),
      ],
      const SizedBox(height: AppEspaciado.sm),
      TextField(
        controller: _notasPlan,
        readOnly: !_gestiona,
        maxLines: 2,
        onChanged: (_) => _marcar(),
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(
          labelText: 'Indicaciones para el socio',
          hintText: 'Ej. Tomar 2 L de agua, evitar frituras',
        ),
      ),
      const SizedBox(height: AppEspaciado.lg),
      EditorPlanNutricion(
        plan: _plan,
        metasPerfil: _metasPerfil,
        editable: _gestiona,
        onCambio: (p) {
          setState(
            () => _plan = p.copiar(
              nombre: _nombrePlan.text,
              notas: _notasPlan.text,
            ),
          );
          _marcar();
        },
      ),
      if (puedeCompartir || (_gestiona && guardado != null)) ...[
        const SizedBox(height: AppEspaciado.sm),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (puedeCompartir)
              TextButton.icon(
                onPressed: _compartir,
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF15803D),
                ),
                icon: const Icon(Icons.chat_rounded),
                label: const Text('Enviar el menú de hoy'),
              ),
            if (_gestiona && r.plan != null)
              TextButton.icon(
                onPressed: _guardando ? null : _quitarPlan,
                style: TextButton.styleFrom(foregroundColor: AppColores.error),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Quitar plan'),
              ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _loQueCome(ResumenNutricion r) {
    final consumos = r.consumosDe(isoFecha(_dia));
    return [
      Row(
        children: [
          for (final d in [7, 14, 30]) ...[
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: ChipApp(
                  texto: '$d días',
                  activo: _rango == d,
                  onTap: () => setState(() => _rango = d),
                ),
              ),
            ),
            if (d != 30) const SizedBox(width: 8),
          ],
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      Text(
        'Cumplió proteínas y grasas ${r.racha.diasCumplidos} de '
        '${r.racha.diasConRegistro} días registrados. Racha: '
        '${r.racha.actual} días (récord ${r.racha.mejor}).',
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 12.5,
          color: AppColores.textoSecundario,
        ),
      ),
      const SizedBox(height: AppEspaciado.md),
      GraficosNutricion(resumen: r, dias: _rango),
      const SizedBox(height: AppEspaciado.lg),
      CalendarioNutricion(
        resumen: r,
        seleccionado: _dia,
        desde: ControladorNutricion.desde,
        onElegir: (d) => setState(() => _dia = d),
      ),
      const SizedBox(height: AppEspaciado.md),
      PortadaDia(resumen: r, dia: _dia),
      const SizedBox(height: AppEspaciado.md),
      ComidasDelDia(consumos: consumos),
      const SizedBox(height: AppEspaciado.md),
      HistorialDias(resumen: r, dias: _rango),
    ];
  }
}

extension on String {
  String ifEmpty(String otro) => isEmpty ? otro : this;
}

/// Botón con ícono de las acciones del plan.
class _BotonAccion extends StatelessWidget {
  final IconData icono;
  final String texto;
  final VoidCallback? onTap;

  const _BotonAccion({required this.icono, required this.texto, this.onTap});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icono, size: 19),
      label: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
  );
}
