import 'dart:async';

import 'package:flutter/material.dart';
import 'package:xnox_app/core/permisos/permisos.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/campana_avisos.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/screen/nutricion_socio_admin_screen.dart';
import 'package:xnox_app/features/nutricion/presentacion/screen/plan_general_screen.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/hojas_plan_nutricion.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

/// Sección "Nutrición" del personal, como en el web: indicadores, la lista
/// de clientes con sus filtros y los planes de dieta generales. Crear,
/// generar y asignar planes pide `mobile_nutricion_gestion`.
class NutricionAdminScreen extends StatefulWidget {
  const NutricionAdminScreen({super.key});

  @override
  State<NutricionAdminScreen> createState() => _NutricionAdminScreenState();
}

class _NutricionAdminScreenState extends State<NutricionAdminScreen> {
  final _repo = RepositorioNutricion();
  List<SocioNutricion> _socios = const [];
  List<PlanGeneralResumen> _planes = const [];
  bool _cargando = true;
  String? _error;
  bool _gestiona = false;
  int _pestana = 0;

  // Clientes
  String _busqueda = '';
  FiltroSocios _filtro = FiltroSocios.todos;
  Timer? _espera;
  List<SocioBusqueda> _otros = const [];
  bool _buscandoOtros = false;

  // Planes
  String? _objetivo;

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
    _espera?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = _socios.isEmpty && _planes.isEmpty;
      _error = null;
    });
    try {
      final r = await Future.wait([_repo.socios(), _repo.planesGenerales()]);
      if (!mounted) return;
      setState(() {
        _socios = r[0] as List<SocioNutricion>;
        _planes = r[1] as List<PlanGeneralResumen>;
        _cargando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = '$e';
        _cargando = false;
      });
    }
  }

  // ---- Clientes -------------------------------------------------------------

  void _alBuscar(String v) {
    setState(() => _busqueda = v);
    _espera?.cancel();
    final texto = v.trim();
    if (texto.length < 2) {
      setState(() => _otros = const []);
      return;
    }
    _espera = Timer(const Duration(milliseconds: 350), () async {
      setState(() => _buscandoOtros = true);
      try {
        final r = await _repo.buscarSocios(texto);
        if (!mounted || texto != _busqueda.trim()) return;
        setState(() {
          _otros = r;
          _buscandoOtros = false;
        });
      } catch (_) {
        if (mounted) setState(() => _buscandoOtros = false);
      }
    });
  }

  List<SocioNutricion> get _filtrados {
    final hoy = DateTime.now();
    final q = _busqueda.trim().toLowerCase();
    return _socios
        .where(
          (s) =>
              _filtro.cumple(s, hoy) &&
              (q.isEmpty ||
                  s.nombre.toLowerCase().contains(q) ||
                  (s.codigo ?? '').contains(q)),
        )
        .toList();
  }

  Future<void> _abrirSocio(int miembroId, String nombre) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            NutricionSocioAdminScreen(miembroId: miembroId, nombre: nombre),
      ),
    );
    if (mounted) _cargar();
  }

  // ---- Planes ---------------------------------------------------------------

  Future<void> _abrirPlan([int id = 0]) async {
    final cambio = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            PlanGeneralScreen(planId: id, socios: _socios, editable: _gestiona),
      ),
    );
    if (cambio == true && mounted) _cargar();
  }

  Future<void> _asignar(PlanGeneralResumen p) async {
    final msg = await asignarPlanGeneral(context, plan: p, conocidos: _socios);
    if (msg == null || !mounted) return;
    mostrarMensaje(context, msg, tipo: TipoMensaje.exito);
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return PantallaApp(
      onRefresh: _cargar,
      children: [
        CabeceraApp(
          titulo: 'Nutrición',
          subtitulo: 'Planes de comida y seguimiento de tus socios',
          acciones: [
            if (_gestiona)
              BotonRedondo(
                icono: Icons.auto_awesome_rounded,
                tooltip: 'Generar dieta',
                onTap: () => _abrirPlan(),
              ),
            const CampanaAvisos(redonda: true),
          ],
        ),
        const SizedBox(height: AppEspaciado.md + 4),
        if (_cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 80),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null && _socios.isEmpty)
          VacioApp(
            icono: Icons.cloud_off_rounded,
            titulo: 'No se pudo cargar',
            texto: '$_error\nDesliza hacia abajo para reintentar.',
          )
        else ...[
          _portada(),
          const SizedBox(height: AppEspaciado.md),
          PestanasApp(
            textos: ['Clientes', 'Planes de dieta (${_planes.length})'],
            activa: _pestana,
            onCambio: (i) => setState(() => _pestana = i),
          ),
          const SizedBox(height: AppEspaciado.md),
          ...(_pestana == 0 ? _clientes() : _planesDieta()),
        ],
      ],
    );
  }

  Widget _portada() {
    final hoy = DateTime.now();
    return PortadaNutricion(
      foto: FotosNutricion.mesa,
      icono: Icons.restaurant_rounded,
      chip: 'Nutrición',
      alto: 170,
      titulo: '${_socios.length} socios en nutrición',
      detalle: '${_planes.length} planes de dieta generales',
      pie: [
        DatoPie(
          icono: Icons.assignment_turned_in_rounded,
          valor: '${_socios.where((s) => s.conPlan).length}',
          pie: 'con plan',
        ),
        DatoPie(
          icono: Icons.edit_calendar_rounded,
          valor: '${_socios.where((s) => s.diasRegistrados7 > 0).length}',
          pie: 'registraron\nesta semana',
        ),
        DatoPie(
          icono: Icons.event_rounded,
          valor: '${_socios.where((s) => s.evaluacionPendiente(hoy)).length}',
          pie: 'evaluaciones\npróximas',
        ),
      ],
    );
  }

  List<Widget> _clientes() {
    final hoy = DateTime.now();
    final lista = _filtrados;
    final ids = _socios.map((s) => s.miembroId).toSet();
    final otros = _otros.where((o) => !ids.contains(o.miembroId)).toList();
    return [
      BuscadorApp(hint: 'Buscar socio por nombre o DNI', onChanged: _alBuscar),
      const SizedBox(height: AppEspaciado.sm + 4),
      FilaChips(
        chips: [
          for (final f in FiltroSocios.values)
            ChipApp(
              texto: f.texto,
              activo: _filtro == f,
              contador: f == FiltroSocios.todos
                  ? null
                  : _socios.where((s) => f.cumple(s, hoy)).length,
              onTap: () => setState(() => _filtro = f),
            ),
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      if (lista.isEmpty && otros.isEmpty && !_buscandoOtros)
        VacioApp(
          icono: Icons.person_search_rounded,
          titulo: _socios.isEmpty
              ? 'Aún no hay socios en nutrición'
              : 'Sin coincidencias',
          texto: 'Busca a cualquier socio para crearle su plan.',
        ),
      for (final s in lista.take(80)) ...[
        _TarjetaSocio(
          socio: s,
          onTap: () => _abrirSocio(s.miembroId, s.nombre),
        ),
        const SizedBox(height: AppEspaciado.sm),
      ],
      if (_buscandoOtros)
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (otros.isNotEmpty) ...[
        const SizedBox(height: AppEspaciado.sm),
        const Text(
          'OTROS SOCIOS — TOCA PARA CREAR SU PLAN',
          style: TextStyle(
            fontSize: 11.5,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w700,
            color: AppColores.textoSecundario,
          ),
        ),
        const SizedBox(height: 8),
        GrupoFilas(
          filas: [
            for (final o in otros.take(20))
              FilaApp(
                inicio: AvatarSocio(nombre: o.nombre, imagen: o.imagen),
                titulo: o.nombre,
                subtitulo: o.codigo ?? 'Sin datos de nutrición',
                fin: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColores.textoSecundario,
                ),
                onTap: () => _abrirSocio(o.miembroId, o.nombre),
              ),
          ],
        ),
      ],
    ];
  }

  List<Widget> _planesDieta() {
    final planes = _planes
        .where((p) => _objetivo == null || p.objetivo == _objetivo)
        .toList();
    return [
      FilaChips(
        chips: [
          ChipApp(
            texto: 'Todos',
            activo: _objetivo == null,
            onTap: () => setState(() => _objetivo = null),
          ),
          for (final o in ObjetivoPlan.todos)
            ChipApp(
              texto: o.texto,
              icono: o.icono,
              activo: _objetivo == o.valor,
              contador: _planes.where((p) => p.objetivo == o.valor).length,
              onTap: () => setState(() => _objetivo = o.valor),
            ),
        ],
      ),
      const SizedBox(height: AppEspaciado.md),
      if (_gestiona) ...[
        AccesoFoto(
          foto: FotosNutricion.plato,
          icono: Icons.auto_awesome_rounded,
          titulo: 'Generar una dieta nueva',
          detalle:
              'Elige el objetivo y se arman las comidas de la semana. '
              'Luego la ajustas y la asignas.',
          onTap: () => _abrirPlan(),
        ),
        const SizedBox(height: AppEspaciado.md),
      ],
      if (planes.isEmpty)
        const VacioApp(
          icono: Icons.library_books_outlined,
          titulo: 'Sin planes generales',
          texto: 'Un plan general se asigna a muchos socios a la vez.',
        ),
      for (final p in planes) ...[
        _TarjetaPlanGeneral(
          plan: p,
          onEditar: () => _abrirPlan(p.id),
          onAsignar: _gestiona ? () => _asignar(p) : null,
        ),
        const SizedBox(height: AppEspaciado.sm + 4),
      ],
    ];
  }
}

/// Fila de un cliente: objetivo, plan, peso y cuándo registró.
class _TarjetaSocio extends StatelessWidget {
  final SocioNutricion socio;
  final VoidCallback onTap;

  const _TarjetaSocio({required this.socio, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final s = socio;
    final hoy = DateTime.now();
    final objetivo = s.objetivoPlan;
    final sinRegistrar = (s.diasSinRegistrar(hoy) ?? 999) > 3;
    final evaluacion = DateTime.tryParse(s.proximaEvaluacion ?? '');
    return TarjetaPlana(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AvatarSocio(nombre: s.nombre, imagen: s.imagen),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (objetivo != null) InsigniaObjetivo(objetivo),
                    Text(
                      s.conPlan ? s.planNombre! : 'Sin plan',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: s.conPlan
                            ? AppColores.textoPrincipal
                            : AppColores.advertencia,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 2,
                  children: [
                    if (s.peso != null)
                      _Dato(
                        Icons.monitor_weight_outlined,
                        s.pesoObjetivo == null
                            ? '${s.peso} kg'
                            : '${s.peso} → ${s.pesoObjetivo} kg',
                      ),
                    _Dato(
                      Icons.edit_calendar_outlined,
                      '${s.textoRegistro(hoy)} · ${s.diasRegistrados7} de 7 días',
                      color: sinRegistrar ? AppColores.advertencia : null,
                    ),
                    if (evaluacion != null)
                      _Dato(
                        Icons.event_outlined,
                        'Evaluación ${evaluacion.day.toString().padLeft(2, '0')}/'
                        '${evaluacion.month.toString().padLeft(2, '0')}',
                        color: s.evaluacionPendiente(hoy)
                            ? AppColores.primario
                            : null,
                      ),
                  ],
                ),
              ],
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

class _Dato extends StatelessWidget {
  final IconData icono;
  final String texto;
  final Color? color;
  const _Dato(this.icono, this.texto, {this.color});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icono, size: 14, color: color ?? AppColores.textoSecundario),
      const SizedBox(width: 3),
      Text(
        texto,
        style: TextStyle(
          fontSize: 12,
          fontWeight: color == null ? FontWeight.w500 : FontWeight.w700,
          color: color ?? AppColores.textoSecundario,
        ),
      ),
    ],
  );
}

/// Tarjeta de un plan general: calorías, reparto de macros y botones.
class _TarjetaPlanGeneral extends StatelessWidget {
  final PlanGeneralResumen plan;
  final VoidCallback onEditar;
  final VoidCallback? onAsignar;

  const _TarjetaPlanGeneral({
    required this.plan,
    required this.onEditar,
    this.onAsignar,
  });

  @override
  Widget build(BuildContext context) {
    final p = plan;
    final objetivo = ObjetivoPlan.de(p.objetivo);
    final reparto = repartoMacros(p.totales);
    return TarjetaPlana(
      onTap: onEditar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconoSuave(
                objetivo?.icono ?? Icons.restaurant_menu_rounded,
                color: objetivo?.color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.nombre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColores.textoPrincipal,
                      ),
                    ),
                    if (objetivo != null) ...[
                      const SizedBox(height: 3),
                      InsigniaObjetivo(objetivo),
                    ],
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${p.kcal.round()}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: ColorMacro.kcal,
                    ),
                  ),
                  const Text(
                    'kcal/día',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColores.textoSecundario,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  for (final (k, v) in [
                    ('proteina', reparto.proteina),
                    ('carbohidrato', reparto.carbohidrato),
                    ('grasa', reparto.grasa),
                  ])
                    if (v > 0)
                      Expanded(
                        flex: v,
                        child: Container(color: ColorMacro.de(k)),
                      ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'P ${p.proteina.round()} g · C ${p.carbohidrato.round()} g · '
            'G ${p.grasa.round()} g',
            style: const TextStyle(
              fontSize: 12,
              color: AppColores.textoSecundario,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${p.dias > 0 ? 'Menú por día' : 'Mismo menú diario'} · '
            '${p.tiempos} comidas'
            '${p.duracionSemanas == null ? '' : ' · ${p.duracionSemanas} semanas'}'
            ' · ${p.asignados == 0 ? 'sin asignar' : 'asignado a ${p.asignados}'}',
            style: const TextStyle(
              fontSize: 12,
              color: AppColores.textoSecundario,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              if (onAsignar != null)
                TextButton.icon(
                  onPressed: onAsignar,
                  icon: const Icon(Icons.group_add_rounded, size: 18),
                  label: const Text('Asignar'),
                ),
              TextButton.icon(
                onPressed: onEditar,
                icon: Icon(
                  onAsignar == null
                      ? Icons.visibility_rounded
                      : Icons.edit_rounded,
                  size: 18,
                ),
                label: Text(onAsignar == null ? 'Ver' : 'Editar'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
