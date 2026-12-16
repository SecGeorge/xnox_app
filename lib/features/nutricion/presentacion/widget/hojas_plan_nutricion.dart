import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/hoja_moderna.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/miembro.dart';
import 'package:xnox_app/features/nutricion/datos/repositorio_nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';
import 'package:xnox_app/features/nutricion/dominio/plan_personal.dart';
import 'package:xnox_app/features/nutricion/presentacion/widget/piezas_nutricion.dart';

double? _numero(String t) => double.tryParse(t.trim().replaceAll(',', '.'));

String _textoNum(double? v) => v == null
    ? ''
    : v == v.roundToDouble()
    ? '${v.toInt()}'
    : '$v';

final _decimales = FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'));

/// Datos del socio para el generador (o vacío en un plan general).
class PerfilGenerador {
  final String? sexo;
  final int? edad;
  final double? peso;
  final double? alturaCm;
  final int actividad;

  const PerfilGenerador({
    this.sexo,
    this.edad,
    this.peso,
    this.alturaCm,
    this.actividad = 3,
  });

  factory PerfilGenerador.de(PerfilNutricion p) => PerfilGenerador(
    sexo: p.sexo,
    edad: p.edad,
    peso: p.peso,
    alturaCm: p.alturaCm,
    actividad: p.actividad < 1 ? 3 : p.actividad,
  );
}

/// "Generar dieta" (GeneradorDieta.vue): objetivo, perfil y preferencias;
/// el backend arma las comidas con el catálogo. Devuelve la dieta o null.
Future<DietaGenerada?> generarDieta(
  BuildContext context, {
  String objetivo = 'perder',
  PerfilGenerador perfil = const PerfilGenerador(),
  double? kcal,
  Map<String, dynamic> preferencias = const {},
  bool deSocio = false,
}) => mostrarHojaModerna<DietaGenerada>(
  context,
  builder: (_) => _HojaGenerador(
    objetivo: ObjetivoPlan.de(objetivo) == null ? 'perder' : objetivo,
    perfil: perfil,
    kcal: kcal,
    preferencias: preferencias,
    deSocio: deSocio,
  ),
);

class _HojaGenerador extends StatefulWidget {
  final String objetivo;
  final PerfilGenerador perfil;
  final double? kcal;
  final Map<String, dynamic> preferencias;
  final bool deSocio;

  const _HojaGenerador({
    required this.objetivo,
    required this.perfil,
    required this.kcal,
    required this.preferencias,
    required this.deSocio,
  });

  @override
  State<_HojaGenerador> createState() => _HojaGeneradorState();
}

class _HojaGeneradorState extends State<_HojaGenerador> {
  final _repo = RepositorioNutricion();
  late String _objetivo = widget.objetivo;
  late String? _sexo = widget.perfil.sexo;
  late int _actividad = widget.perfil.actividad;
  late final _edad = TextEditingController(
    text: widget.perfil.edad?.toString() ?? '',
  );
  late final _peso = TextEditingController(text: _textoNum(widget.perfil.peso));
  late final _altura = TextEditingController(
    text: _textoNum(widget.perfil.alturaCm),
  );
  late final _kcal = TextEditingController(text: _textoNum(widget.kcal));
  late final Map<String, bool> _pref = {
    'colaciones': widget.preferencias['colaciones'] != false,
    'variado': widget.preferencias['variado'] != false,
    'sin_lacteos': widget.preferencias['sin_lacteos'] == true,
    'sin_gluten': widget.preferencias['sin_gluten'] == true,
    'vegetariano': widget.preferencias['vegetariano'] == true,
  };
  bool _generando = false;

  static const _textosPref = {
    'colaciones': 'Incluir colaciones',
    'variado': 'Menú distinto cada día',
    'sin_lacteos': 'Sin lácteos',
    'sin_gluten': 'Sin gluten',
    'vegetariano': 'Vegetariana',
  };

  @override
  void dispose() {
    for (final c in [_edad, _peso, _altura, _kcal]) {
      c.dispose();
    }
    super.dispose();
  }

  MetasGenerador get _metas => metasPerfil(
    _objetivo,
    peso: _numero(_peso.text),
    alturaCm: _numero(_altura.text),
    edad: int.tryParse(_edad.text.trim()),
    sexo: _sexo,
    actividad: _actividad,
    kcalManual: _numero(_kcal.text),
  );

  Future<void> _generar() async {
    final kcal = _numero(_kcal.text);
    if (kcal != null && (kcal < 800 || kcal > 6000)) {
      mostrarMensaje(
        context,
        'Las calorías deben estar entre 800 y 6000',
        tipo: TipoMensaje.advertencia,
      );
      return;
    }
    setState(() => _generando = true);
    try {
      final d = await _repo.generarPlan(
        objetivo: _objetivo,
        perfil: {
          'sexo': _sexo ?? '',
          'edad': int.tryParse(_edad.text.trim()),
          'peso': _numero(_peso.text),
          'altura_cm': _numero(_altura.text),
          'actividad': _actividad,
        },
        preferencias: _pref,
        kcalObjetivo: kcal,
      );
      if (!mounted) return;
      Navigator.pop(context, d);
    } catch (e) {
      if (!mounted) return;
      setState(() => _generando = false);
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = _metas;
    return HojaModerna(
      icono: Icons.auto_awesome_rounded,
      titulo: 'Generar dieta',
      subtitulo: 'Arma las comidas con el catálogo según el objetivo',
      alturaMaxima: 0.94,
      pie: BotonHoja(
        texto: 'Generar dieta',
        icono: Icons.auto_awesome_rounded,
        cargando: _generando,
        onPressed: _generar,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Titulo('1', 'Objetivo de la dieta'),
          for (final o in ObjetivoPlan.todos) ...[
            _OpcionObjetivo(
              objetivo: o,
              activo: _objetivo == o.valor,
              onTap: () => setState(() => _objetivo = o.valor),
            ),
            const SizedBox(height: 6),
          ],
          const SizedBox(height: AppEspaciado.md),
          const _Titulo('2', 'Perfil'),
          Text(
            widget.deSocio
                ? 'Datos del socio; cámbialos aquí solo para este cálculo.'
                : 'Opcional: con peso y estatura las calorías se calculan; '
                      'sin ellos se usan las típicas del objetivo.',
            style: const TextStyle(
              fontSize: 12.5,
              color: AppColores.textoSecundario,
            ),
          ),
          const SizedBox(height: AppEspaciado.sm),
          Row(
            children: [
              for (final (v, t, i) in [
                ('M', 'Hombre', Icons.male_rounded),
                ('F', 'Mujer', Icons.female_rounded),
              ]) ...[
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: ChipApp(
                      texto: t,
                      icono: i,
                      activo: _sexo == v,
                      onTap: () =>
                          setState(() => _sexo = _sexo == v ? null : v),
                    ),
                  ),
                ),
                if (v == 'M') const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: AppEspaciado.sm),
          Row(
            children: [
              Expanded(child: _campo(_edad, 'Edad', 'años', decimal: false)),
              const SizedBox(width: 8),
              Expanded(child: _campo(_peso, 'Peso', 'kg')),
              const SizedBox(width: 8),
              Expanded(
                child: _campo(_altura, 'Estatura', 'cm', decimal: false),
              ),
            ],
          ),
          const SizedBox(height: AppEspaciado.sm),
          DropdownButtonFormField<int>(
            initialValue: _actividad,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Nivel de actividad'),
            items: [
              for (final e in PerfilNutricion.actividades.entries)
                DropdownMenuItem(value: e.key, child: Text(e.value)),
            ],
            onChanged: (v) => setState(() => _actividad = v ?? 3),
          ),
          const SizedBox(height: AppEspaciado.md),
          TarjetaPlana(
            color: AppColores.exito.withValues(alpha: 0.06),
            colorBorde: AppColores.exito.withValues(alpha: 0.3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m.calculado
                      ? 'Cálculo recomendado'
                      : 'Cálculo recomendado (típico del objetivo)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColores.exito,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    for (final (t, v, k) in [
                      ('Calorías', '${m.kcal}', 'kcal'),
                      ('Proteínas', '${m.proteina} g', 'proteina'),
                      ('Carbos', '${m.carbohidrato} g', 'carbohidrato'),
                      ('Grasas', '${m.grasa} g', 'grasa'),
                    ])
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t,
                              style: const TextStyle(
                                fontSize: 11,
                                color: AppColores.textoSecundario,
                              ),
                            ),
                            Text(
                              v,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: ColorMacro.de(k),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppEspaciado.sm),
          _campo(
            _kcal,
            'Calorías por día (opcional, reemplaza el cálculo)',
            'kcal',
            decimal: false,
          ),
          const SizedBox(height: AppEspaciado.md),
          const _Titulo('3', 'Preferencias'),
          for (final k in _textosPref.keys)
            SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(_textosPref[k]!),
              value: _pref[k]!,
              onChanged: (v) => setState(() => _pref[k] = v),
            ),
          const Text(
            'Después puedes cambiar cualquier alimento o cantidad.',
            style: TextStyle(fontSize: 12, color: AppColores.textoSecundario),
          ),
        ],
      ),
    );
  }

  Widget _campo(
    TextEditingController c,
    String etiqueta,
    String sufijo, {
    bool decimal = true,
  }) => TextField(
    controller: c,
    onChanged: (_) => setState(() {}),
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    inputFormatters: [
      decimal ? _decimales : FilteringTextInputFormatter.digitsOnly,
    ],
    decoration: InputDecoration(labelText: etiqueta, suffixText: sufijo),
  );
}

class _Titulo extends StatelessWidget {
  final String paso;
  final String texto;
  const _Titulo(this.paso, this.texto);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        CircleAvatar(
          radius: 11,
          backgroundColor: AppColores.primario,
          child: Text(
            paso,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          texto,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: AppColores.textoPrincipal,
          ),
        ),
      ],
    ),
  );
}

/// Botón de un objetivo de plan con su color e ícono.
class _OpcionObjetivo extends StatelessWidget {
  final ObjetivoPlan objetivo;
  final bool activo;
  final VoidCallback onTap;

  const _OpcionObjetivo({
    required this.objetivo,
    required this.activo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = objetivo.color;
    return TarjetaPlana(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      color: activo ? c.withValues(alpha: 0.08) : null,
      colorBorde: activo ? c : null,
      child: Row(
        children: [
          IconoSuave(objetivo.icono, color: c, tamano: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  objetivo.texto,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColores.textoPrincipal,
                  ),
                ),
                Text(
                  objetivo.detalle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColores.textoSecundario,
                  ),
                ),
              ],
            ),
          ),
          if (activo) Icon(Icons.check_circle_rounded, color: c),
        ],
      ),
    );
  }
}

/// Etiqueta de color con el objetivo del plan.
class InsigniaObjetivo extends StatelessWidget {
  final ObjetivoPlan objetivo;
  const InsigniaObjetivo(this.objetivo, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: objetivo.color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(objetivo.icono, size: 13, color: objetivo.color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            objetivo.texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: objetivo.color,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Avatar del socio: su foto o sus iniciales.
class AvatarSocio extends StatelessWidget {
  final String nombre;
  final String? imagen;
  final double radio;

  const AvatarSocio({
    super.key,
    required this.nombre,
    this.imagen,
    this.radio = 22,
  });

  @override
  Widget build(BuildContext context) {
    final generica = (imagen ?? '').contains('usuario.png');
    final url = generica ? null : FotoAlimento.url(imagen);
    return CircleAvatar(
      radius: radio,
      backgroundColor: AppColores.primario.withValues(alpha: 0.1),
      foregroundImage: url == null
          ? null
          : ResizeImage(NetworkImage(url), width: (radio * 6).ceil()),
      onForegroundImageError: url == null ? null : (_, _) {},
      child: Text(
        Miembro.inicialesDe(nombre),
        style: TextStyle(
          fontSize: radio * 0.6,
          color: AppColores.primario,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// Busca socios y les copia un plan general (DialogoAsignar.vue). Devuelve
/// el mensaje del servidor si se asignó.
Future<String?> asignarPlanGeneral(
  BuildContext context, {
  required PlanGeneralResumen plan,
  List<SocioNutricion> conocidos = const [],
}) => mostrarHojaModerna<String>(
  context,
  builder: (_) => _HojaAsignar(plan: plan, conocidos: conocidos),
);

class _HojaAsignar extends StatefulWidget {
  final PlanGeneralResumen plan;
  final List<SocioNutricion> conocidos;
  const _HojaAsignar({required this.plan, required this.conocidos});

  @override
  State<_HojaAsignar> createState() => _HojaAsignarState();
}

class _HojaAsignarState extends State<_HojaAsignar> {
  final _repo = RepositorioNutricion();
  final _elegidos = <int, SocioBusqueda>{};
  Timer? _espera;
  List<SocioBusqueda> _resultados = const [];
  String _texto = '';
  bool _buscando = false;
  bool _asignando = false;

  @override
  void dispose() {
    _espera?.cancel();
    super.dispose();
  }

  void _alEscribir(String v) {
    _texto = v.trim();
    _espera?.cancel();
    if (_texto.length < 2) {
      setState(() => _resultados = const []);
      return;
    }
    _espera = Timer(const Duration(milliseconds: 350), _buscar);
  }

  Future<void> _buscar() async {
    final texto = _texto;
    setState(() => _buscando = true);
    try {
      final r = await _repo.buscarSocios(texto);
      if (!mounted || texto != _texto) return;
      setState(() {
        _resultados = r;
        _buscando = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resultados = const [];
        _buscando = false;
      });
    }
  }

  String? _planDe(int miembroId) {
    for (final s in widget.conocidos) {
      if (s.miembroId == miembroId) return s.planNombre;
    }
    return null;
  }

  Future<void> _asignar() async {
    final reemplazos = _elegidos.keys.where((id) => _planDe(id) != null);
    if (reemplazos.isNotEmpty) {
      final ok = await confirmarDialog(
        context,
        titulo: 'Reemplazar planes',
        mensaje:
            '${reemplazos.length} de los socios elegidos ya tienen un plan y '
            'se reemplazará por este.',
        icono: Icons.swap_horiz_rounded,
        textoConfirmar: 'Sí, asignar',
      );
      if (!ok) return;
    }
    setState(() => _asignando = true);
    try {
      final msg = await _repo.asignarPlanGeneral(
        widget.plan.id,
        _elegidos.keys.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context, msg);
    } catch (e) {
      if (!mounted) return;
      setState(() => _asignando = false);
      mostrarMensaje(context, '$e', tipo: TipoMensaje.error);
    }
  }

  Widget _fila(SocioBusqueda s) {
    final elegido = _elegidos.containsKey(s.miembroId);
    final plan = _planDe(s.miembroId);
    return FilaApp(
      inicio: AvatarSocio(nombre: s.nombre, imagen: s.imagen),
      titulo: s.nombre,
      subtitulo: [
        if (s.codigo != null) s.codigo!,
        if (plan != null) 'Tiene: $plan',
      ].join(' · '),
      fin: Icon(
        elegido ? Icons.check_circle_rounded : Icons.circle_outlined,
        color: elegido ? AppColores.primario : AppColores.textoSecundario,
      ),
      onTap: () => setState(() {
        elegido ? _elegidos.remove(s.miembroId) : _elegidos[s.miembroId] = s;
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final otros = _resultados.where((s) => !_elegidos.containsKey(s.miembroId));
    return HojaModerna(
      icono: Icons.group_add_rounded,
      titulo: 'Asignar «${widget.plan.nombre}»',
      subtitulo:
          '${widget.plan.kcal.round()} kcal al día · se copia a cada '
          'socio y luego puedes ajustarlo',
      alturaMaxima: 0.94,
      pie: BotonHoja(
        texto: _elegidos.isEmpty
            ? 'Elige al menos un socio'
            : 'Asignar a ${_elegidos.length} socio(s)',
        icono: Icons.check_rounded,
        cargando: _asignando,
        onPressed: _elegidos.isEmpty ? null : _asignar,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BuscadorApp(
            hint: 'Buscar socio por nombre o DNI',
            onChanged: _alEscribir,
          ),
          const SizedBox(height: AppEspaciado.md),
          if (_elegidos.isNotEmpty) ...[
            Text(
              'ELEGIDOS (${_elegidos.length})',
              style: const TextStyle(
                fontSize: 11.5,
                letterSpacing: 1.2,
                fontWeight: FontWeight.w700,
                color: AppColores.textoSecundario,
              ),
            ),
            const SizedBox(height: 6),
            GrupoFilas(filas: [for (final s in _elegidos.values) _fila(s)]),
            const SizedBox(height: AppEspaciado.md),
          ],
          if (_buscando)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_texto.length >= 2 && otros.isEmpty && _elegidos.isEmpty)
            const VacioApp(
              icono: Icons.search_off_rounded,
              titulo: 'Sin coincidencias',
            )
          else if (otros.isNotEmpty)
            GrupoFilas(filas: [for (final s in otros.take(30)) _fila(s)])
          else if (_elegidos.isEmpty)
            const VacioApp(
              icono: Icons.person_search_rounded,
              titulo: '¿A quién se lo asignas?',
              texto: 'Escribe al menos 2 letras del nombre o el DNI.',
            ),
        ],
      ),
    );
  }
}

/// Elige un plan general para un socio. Devuelve el elegido.
Future<PlanGeneralResumen?> elegirPlanGeneral(
  BuildContext context,
  List<PlanGeneralResumen> planes,
) => mostrarHojaModerna<PlanGeneralResumen>(
  context,
  builder: (ctx) => HojaModerna(
    icono: Icons.library_books_rounded,
    titulo: 'Usar un plan general',
    subtitulo: 'Se copia al socio y reemplaza su plan actual',
    child: planes.isEmpty
        ? const VacioApp(
            icono: Icons.library_books_outlined,
            titulo: 'Aún no hay planes generales',
            texto: 'Créalos en Nutrición › Planes de dieta.',
          )
        : GrupoFilas(
            filas: [
              for (final p in planes)
                FilaApp(
                  inicio: IconoSuave(
                    ObjetivoPlan.de(p.objetivo)?.icono ??
                        Icons.restaurant_menu_rounded,
                    color: ObjetivoPlan.de(p.objetivo)?.color,
                  ),
                  titulo: p.nombre,
                  subtitulo:
                      '${p.kcal.round()} kcal · '
                      '${p.dias > 0 ? 'Menú por día' : 'Mismo menú diario'}'
                      ' · ${p.tiempos} comidas',
                  fin: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.pop(ctx, p),
                ),
            ],
          ),
  ),
);
