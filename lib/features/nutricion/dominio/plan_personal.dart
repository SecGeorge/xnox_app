import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:xnox_app/features/nutricion/dominio/nutricion.dart';

/// Nutrición vista por el personal: lo mismo que el web
/// (Nutricion.vue, NutricionSocio.vue, EditorPlan.vue y formato.js) para que
/// un plan armado en la app y uno armado en el sistema sean iguales.

double? _numONull(dynamic v) =>
    v == null || '$v'.isEmpty ? null : double.tryParse('$v');
int _ent(dynamic v) => int.tryParse('${v ?? ''}') ?? 0;
String? _texto(dynamic v) {
  final t = '${v ?? ''}'.trim();
  return t.isEmpty ? null : t;
}

// ---- Catálogos -------------------------------------------------------------

/// Objetivo de un plan (OBJETIVOS_PLAN del web).
class ObjetivoPlan {
  final String valor;
  final String texto;
  final String detalle;
  final IconData icono;
  final Color color;

  const ObjetivoPlan(
    this.valor,
    this.texto,
    this.detalle,
    this.icono,
    this.color,
  );

  static const todos = [
    ObjetivoPlan(
      'perder',
      'Bajar de peso',
      'Déficit calórico y control de grasa',
      Icons.monitor_weight_rounded,
      Color(0xFF1BAF7A),
    ),
    ObjetivoPlan(
      'subir',
      'Subir de peso',
      'Superávit calórico saludable',
      Icons.trending_up_rounded,
      Color(0xFFEB6834),
    ),
    ObjetivoPlan(
      'masa',
      'Ganar masa muscular',
      'Alta en proteínas y energía',
      Icons.fitness_center_rounded,
      Color(0xFF2A78D6),
    ),
    ObjetivoPlan(
      'mantener',
      'Mantenimiento',
      'Equilibrio y bienestar',
      Icons.balance_rounded,
      Color(0xFF4A3AA7),
    ),
    ObjetivoPlan(
      'saludable',
      'Saludable',
      'Alimentación balanceada',
      Icons.eco_rounded,
      Color(0xFF008300),
    ),
  ];

  static ObjetivoPlan? de(String? valor) {
    for (final o in todos) {
      if (o.valor == valor) return o;
    }
    return null;
  }

  /// Objetivo del perfil del socio (perder | mantener | ganar) → del plan.
  static String desdePerfil(String? objetivo) => switch (objetivo) {
    'perder' => 'perder',
    'ganar' => 'masa',
    _ => 'mantener',
  };
}

/// Días de la semana de un plan por día (1 = lunes).
const diasSemana = {
  1: 'Lunes',
  2: 'Martes',
  3: 'Miércoles',
  4: 'Jueves',
  5: 'Viernes',
  6: 'Sábado',
  7: 'Domingo',
};

String diaCorto(int dia) => (diasSemana[dia] ?? '').substring(0, 3);

/// 1 = lunes … 7 = domingo.
int diaDeSemana(DateTime d) => d.weekday;

const duracionesSemanas = [1, 2, 3, 4, 6, 8, 10, 12, 16, 24];

/// Colores de los macros del web (COLOR_MACRO).
class ColorMacro {
  ColorMacro._();
  static const kcal = Color(0xFFEB6834);
  static const proteina = Color(0xFF2A78D6);
  static const carbohidrato = Color(0xFF1BAF7A);
  static const grasa = Color(0xFFEDA100);
  static const fibra = Color(0xFF008300);

  static Color de(String clave) => switch (clave) {
    'proteina' => proteina,
    'carbohidrato' => carbohidrato,
    'grasa' => grasa,
    'fibra' => fibra,
    _ => kcal,
  };
}

// ---- Cálculos --------------------------------------------------------------

/// Ítems que se comen un día: los de ese día + los de todos los días.
List<ItemPlan> itemsDelDia(Iterable<ItemPlan> items, int dia) =>
    items.where((i) => i.dia == null || i.dia == dia).toList();

Map<String, double> totalItems(Iterable<ItemPlan> items) =>
    sumarAportes(items.map((i) => i.aporte));

/// % de las kcal que aporta cada macro.
({int proteina, int carbohidrato, int grasa}) repartoMacros(
  Map<String, double> total,
) {
  final kp = (total['proteina'] ?? 0) * 4;
  final kc = (total['carbohidrato'] ?? 0) * 4;
  final kg = (total['grasa'] ?? 0) * 9;
  final suma = kp + kc + kg;
  if (suma <= 0) return (proteina: 0, carbohidrato: 0, grasa: 0);
  final p = (kp / suma * 100).round();
  final g = (kg / suma * 100).round();
  return (proteina: p, carbohidrato: 100 - p - g, grasa: g);
}

/// Qué tan cerca está un total de su meta (TOLERANCIA del editor web).
enum TonoMeta { sinMeta, falta, ok, pasa }

class EstadoMeta {
  final TonoMeta tono;
  final double ratio;
  final String texto;
  const EstadoMeta(this.tono, this.ratio, this.texto);
}

const _tolerancia = {
  'kcal': (0.9, 1.1),
  'proteina': (0.9, null),
  'carbohidrato': (0.85, 1.15),
  'grasa': (0.85, 1.15),
  'fibra': (0.9, null),
};

EstadoMeta evaluarMeta(String clave, double valor, double meta) {
  if (meta <= 0) return const EstadoMeta(TonoMeta.sinMeta, 0, 'Sin meta');
  final ratio = valor / meta;
  final (bajo, alto) = _tolerancia[clave] ?? (0.9, 1.1);
  final n = Nutriente.de(clave);
  final dif = '${(meta - valor).abs().round()} ${n.unidad}';
  if (ratio < bajo) return EstadoMeta(TonoMeta.falta, ratio, 'Faltan $dif');
  if (alto != null && ratio > alto) {
    return EstadoMeta(TonoMeta.pasa, ratio, 'Se pasa $dif');
  }
  return EstadoMeta(TonoMeta.ok, ratio, 'En la meta');
}

/// Metas de un objetivo para el generador (espejo de
/// NutricionGenerador::metas / metasPerfil del web).
class MetasGenerador {
  final int kcal;
  final int proteina;
  final int carbohidrato;
  final int grasa;

  /// Calculado con peso y estatura (si no, típico del objetivo).
  final bool calculado;

  const MetasGenerador(
    this.kcal,
    this.proteina,
    this.carbohidrato,
    this.grasa,
    this.calculado,
  );
}

const _factorObjetivo = {
  'perder': (0.8, 2.0, 0.30, 1600),
  'subir': (1.15, 1.6, 0.20, 2600),
  'masa': (1.1, 2.0, 0.28, 2500),
  'mantener': (1.0, 1.6, 0.25, 2000),
  'saludable': (1.0, 1.4, 0.22, 1900),
};

const _factorActividad = {1: 1.2, 2: 1.375, 3: 1.55, 4: 1.725, 5: 1.9};

double _basal(double peso, double altura, int? edad, String? sexo) {
  var e = edad ?? 0;
  if (e < 10 || e > 100) e = 30;
  final ajuste = sexo == 'M'
      ? 5
      : sexo == 'F'
      ? -161
      : -78;
  return 10 * peso + 6.25 * altura - 5 * e + ajuste;
}

MetasGenerador metasPerfil(
  String objetivo, {
  double? peso,
  double? alturaCm,
  int? edad,
  String? sexo,
  int actividad = 3,
  double? kcalManual,
}) {
  final (factor, protKg, protPct, kcalTipica) =
      _factorObjetivo[objetivo] ?? _factorObjetivo['mantener']!;
  final p = peso ?? 0;
  final a = alturaCm ?? 0;
  double kcal;
  var calculado = false;
  if ((kcalManual ?? 0) >= 800) {
    kcal = kcalManual!;
  } else if (p > 0 && a > 0) {
    kcal =
        _basal(p, a, edad, sexo) *
        (_factorActividad[actividad] ?? 1.55) *
        factor;
    calculado = true;
  } else {
    kcal = kcalTipica.toDouble();
  }
  kcal = ((kcal / 10).round() * 10).clamp(1000, 5000).toDouble();
  var proteina = p > 0 ? p * protKg : kcal * protPct / 4;
  proteina = math.min(proteina, kcal * 0.35 / 4);
  final grasa = kcal * 0.27 / 9;
  final carbohidrato = math.max(0, (kcal - proteina * 4 - grasa * 9) / 4);
  return MetasGenerador(
    kcal.round(),
    proteina.round(),
    carbohidrato.round(),
    grasa.round(),
    calculado,
  );
}

/// Metas sugeridas por el perfil: espejo de NutricionDominio::calcularMetas.
/// null si falta peso o estatura.
Map<String, MetaNutricion>? sugerirMetas({
  double? peso,
  double? alturaCm,
  int? edad,
  String? sexo,
  int actividad = 2,
  String objetivo = 'mantener',
}) {
  final p = peso ?? 0;
  final a = alturaCm ?? 0;
  if (p <= 0 || a <= 0) return null;
  final gasto =
      _basal(p, a, edad, sexo) * (_factorActividad[actividad] ?? 1.375);
  final kcal =
      gasto *
      switch (objetivo) {
        'perder' => 0.8,
        'ganar' => 1.1,
        _ => 1.0,
      };
  final proteina = p * (objetivo == 'mantener' ? 1.6 : 2.0);
  final grasa = kcal * 0.25 / 9;
  final carbohidrato = math.max(0.0, (kcal - proteina * 4 - grasa * 9) / 4);
  MetaNutricion m(String clave, num cantidad, String regla) => MetaNutricion(
    clave: clave,
    cantidad: cantidad.roundToDouble(),
    regla: regla,
    origen: 'auto',
  );
  return {
    'kcal': m('kcal', kcal, 'rango'),
    'proteina': m('proteina', proteina, 'minimo'),
    'grasa': m('grasa', grasa, 'maximo'),
    'carbohidrato': m('carbohidrato', carbohidrato, 'rango'),
    'azucar': m('azucar', kcal * 0.10 / 4, 'maximo'),
    'grasa_saturada': m('grasa_saturada', kcal * 0.10 / 9, 'maximo'),
    'sodio': m('sodio', 2000, 'maximo'),
    'fibra': m('fibra', math.max(25, (kcal / 1000 * 14).round()), 'minimo'),
  };
}

/// Objetivo del perfil según el peso meta (como en "Perfil y metas").
String objetivoPorPeso(double actual, double meta) {
  if (meta < actual - 1) return 'perder';
  if (meta > actual + 1) return 'ganar';
  return 'mantener';
}

/// Errores de "Perfil y metas"; vacío si se puede guardar.
List<String> validarPerfilSocio({
  double? peso,
  double? alturaCm,
  double? pesoObjetivo,
}) => [
  if (peso == null || peso < 20 || peso > 300)
    'El peso debe estar entre 20 y 300 kg',
  if (alturaCm == null || alturaCm < 100 || alturaCm > 250)
    'La estatura debe estar entre 100 y 250 cm',
  if (pesoObjetivo != null && (pesoObjetivo < 20 || pesoObjetivo > 300))
    'El peso objetivo debe estar entre 20 y 300 kg',
];

// ---- Plan en edición --------------------------------------------------------

/// Horarios, nombres de cada comida ('dia|tiempo', 0 = todos los días),
/// preferencias del generador y metas propias del plan.
class ConfigPlan {
  final Map<String, String> horarios;
  final Map<String, String> nombres;
  final Map<String, dynamic> preferencias;
  final Map<String, double> metas;

  const ConfigPlan({
    this.horarios = const {},
    this.nombres = const {},
    this.preferencias = const {},
    this.metas = const {},
  });

  factory ConfigPlan.desdeJson(Map? j) {
    Map<String, dynamic> m(dynamic v) =>
        v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
    final c = m(j);
    return ConfigPlan(
      horarios: {
        for (final e in m(c['horarios']).entries)
          if (_texto(e.value) != null) e.key: '${e.value}',
      },
      nombres: {
        for (final e in m(c['nombres']).entries)
          if (_texto(e.value) != null) e.key: '${e.value}',
      },
      preferencias: m(c['preferencias']),
      metas: {
        for (final e in m(c['metas']).entries)
          if ((_numONull(e.value) ?? 0) > 0) e.key: _numONull(e.value)!,
      },
    );
  }

  ConfigPlan copiar({
    Map<String, String>? horarios,
    Map<String, String>? nombres,
    Map<String, dynamic>? preferencias,
    Map<String, double>? metas,
  }) => ConfigPlan(
    horarios: horarios ?? this.horarios,
    nombres: nombres ?? this.nombres,
    preferencias: preferencias ?? this.preferencias,
    metas: metas ?? this.metas,
  );

  bool get variado => preferencias['variado'] == true;

  Map<String, dynamic> aJson() => {
    'horarios': horarios,
    'nombres': nombres,
    'preferencias': preferencias,
    'metas': metas,
  };
}

/// Plan que se arma (de un socio o general). Inmutable: cada cambio
/// devuelve uno nuevo, como el `$emit("cambiar")` del editor web.
class PlanEditable {
  final String nombre;
  final String notas;
  final String? objetivo;
  final int? duracionSemanas;
  final String? fechaInicio;
  final double? kcalObjetivo;
  final List<ItemPlan> items;
  final ConfigPlan config;

  const PlanEditable({
    this.nombre = '',
    this.notas = '',
    this.objetivo,
    this.duracionSemanas,
    this.fechaInicio,
    this.kcalObjetivo,
    this.items = const [],
    this.config = const ConfigPlan(),
  });

  factory PlanEditable.desdePlan(PlanNutricion p) => PlanEditable(
    nombre: p.nombre,
    notas: p.notas ?? '',
    objetivo: p.objetivo,
    duracionSemanas: p.duracionSemanas,
    fechaInicio: p.fechaInicio,
    kcalObjetivo: p.kcalObjetivo,
    items: [for (final i in p.items) i],
    config: ConfigPlan.desdeJson(p.config),
  );

  PlanEditable copiar({
    String? nombre,
    String? notas,
    String? Function()? objetivo,
    int? Function()? duracionSemanas,
    String? Function()? fechaInicio,
    double? Function()? kcalObjetivo,
    List<ItemPlan>? items,
    ConfigPlan? config,
  }) => PlanEditable(
    nombre: nombre ?? this.nombre,
    notas: notas ?? this.notas,
    objetivo: objetivo == null ? this.objetivo : objetivo(),
    duracionSemanas: duracionSemanas == null
        ? this.duracionSemanas
        : duracionSemanas(),
    fechaInicio: fechaInicio == null ? this.fechaInicio : fechaInicio(),
    kcalObjetivo: kcalObjetivo == null ? this.kcalObjetivo : kcalObjetivo(),
    items: items ?? this.items,
    config: config ?? this.config,
  );

  /// Menú distinto cada día (lo deduce como el web si no se eligió).
  bool get porDia =>
      items.isEmpty || items.any((i) => i.dia != null) || config.variado;

  /// Errores al guardar (mismos textos del web); null si está bien.
  String? validar({bool pideNombre = false}) {
    if (pideNombre && nombre.trim().isEmpty) {
      return 'Escribe el nombre del plan';
    }
    if (items.isEmpty) return 'Agrega al menos un alimento o genera la dieta';
    if (items.any((i) => !(i.cantidadG > 0))) {
      return 'Revisa las cantidades: deben ser mayores a 0 g';
    }
    return null;
  }

  /// `plan` de guardar_plan (con_dias) y guardar_plan_general.
  Map<String, dynamic> aPayload({bool conFechaInicio = true}) => {
    'nombre': nombre.trim(),
    'notas': notas.trim(),
    'objetivo': objetivo,
    'duracion_semanas': duracionSemanas,
    if (conFechaInicio) 'fecha_inicio': fechaInicio,
    'kcal_objetivo': kcalObjetivo,
    'config': config.aJson(),
    'items': [for (final i in items) i.aJson()],
  };

  // ---- Lo que hace el editor ------------------------------------------------

  /// Ítems visibles: en modo por día, los del [dia] y los comunes.
  List<ItemPlan> vista(int? dia) => dia == null
      ? items.where((i) => i.dia == null).toList()
      : itemsDelDia(items, dia);

  /// Comidas que se muestran: las del horario y las que tienen alimentos.
  List<TiempoComida> tiempos(int? dia) {
    final v = vista(dia);
    return [
      for (final t in TiempoComida.plan)
        if (config.horarios.containsKey(t.clave) ||
            v.any((i) => i.tiempo == t.clave))
          t,
    ];
  }

  String horaDe(String tiempo) =>
      config.horarios[tiempo] ?? TiempoComida.de(tiempo).hora;

  /// Nombre propio de la comida ("Avena con plátano"), o null.
  String? nombrePropio(String tiempo, int? dia) =>
      config.nombres['${dia ?? 0}|$tiempo'] ??
      (dia != null ? config.nombres['0|$tiempo'] : null);

  /// El propio o los alimentos: "Pan, huevo y palta".
  String nombreComida(String tiempo, int? dia) {
    final propio = nombrePropio(tiempo, dia);
    if (propio != null) return propio;
    final n = [
      for (final i in vista(dia))
        if (i.tiempo == tiempo) i.alimento.nombre.split(' (').first,
    ];
    if (n.isEmpty) return 'Sin alimentos aún';
    if (n.length == 1) return n.first;
    return '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';
  }

  PlanEditable agregar(ItemPlan item) {
    final horarios = {...config.horarios};
    horarios.putIfAbsent(item.tiempo, () => horaDe(item.tiempo));
    return copiar(
      items: [...items, item],
      config: config.copiar(horarios: horarios),
    );
  }

  PlanEditable quitar(ItemPlan item) => copiar(items: [...items]..remove(item));

  PlanEditable reemplazar(ItemPlan viejo, ItemPlan nuevo) {
    final lista = [...items];
    final k = lista.indexOf(viejo);
    if (k >= 0) lista[k] = nuevo;
    return copiar(items: lista);
  }

  PlanEditable agregarComida(String tiempo) => copiar(
    config: config.copiar(
      horarios: {...config.horarios, tiempo: horaDe(tiempo)},
    ),
  );

  /// Quita los alimentos de esa comida en la vista; si ya no queda ninguno
  /// en otros días, también su horario.
  PlanEditable quitarComida(String tiempo, int? dia) {
    final fuera = vista(dia).where((i) => i.tiempo == tiempo).toSet();
    final quedan = items.where((i) => !fuera.contains(i)).toList();
    final horarios = {...config.horarios};
    if (!quedan.any((i) => i.tiempo == tiempo)) horarios.remove(tiempo);
    return copiar(
      items: quedan,
      config: config.copiar(horarios: horarios),
    );
  }

  PlanEditable cambiarHora(String tiempo, String hora) => copiar(
    config: config.copiar(horarios: {...config.horarios, tiempo: hora}),
  );

  PlanEditable cambiarNombre(String tiempo, int? dia, String nombre) {
    final nombres = {...config.nombres};
    final clave = '${dia ?? 0}|$tiempo';
    if (nombre.trim().isEmpty) {
      nombres.remove(clave);
    } else {
      nombres[clave] = nombre.trim();
    }
    return copiar(config: config.copiar(nombres: nombres));
  }

  /// Lo de "todos los días" pasa a cada día para poder variarlo.
  PlanEditable pasarAPorDia() {
    final lista = <ItemPlan>[
      for (final i in items)
        if (i.dia != null)
          i
        else
          for (final d in diasSemana.keys) i.copiar(dia: () => d),
    ];
    final nombres = <String, String>{};
    for (final e in config.nombres.entries) {
      final [d, t] = e.key.split('|');
      if (d == '0') {
        for (final x in diasSemana.keys) {
          nombres['$x|$t'] = e.value;
        }
      } else {
        nombres[e.key] = e.value;
      }
    }
    return copiar(
      items: lista,
      config: config.copiar(
        nombres: nombres,
        preferencias: {...config.preferencias, 'variado': true},
      ),
    );
  }

  /// Usa el menú de [dia] para todos los días y borra los demás.
  PlanEditable pasarATodos(int dia) {
    final lista = [
      for (final i in items)
        if (i.dia == null || i.dia == dia) i.copiar(dia: () => null),
    ];
    final nombres = <String, String>{};
    for (final e in config.nombres.entries) {
      final [d, t] = e.key.split('|');
      if (d == '$dia' || (d == '0' && !nombres.containsKey('0|$t'))) {
        nombres['0|$t'] = e.value;
      }
    }
    final pref = {...config.preferencias}..remove('variado');
    return copiar(
      items: lista,
      config: config.copiar(nombres: nombres, preferencias: pref),
    );
  }

  /// Reemplaza el menú de [destinos] por el de [origen].
  PlanEditable copiarDia(int origen, List<int> destinos) {
    final delOrigen = items.where((i) => i.dia == origen).toList();
    final lista = [
      for (final i in items)
        if (i.dia == null || !destinos.contains(i.dia)) i,
      for (final d in destinos)
        for (final i in delOrigen) i.copiar(dia: () => d),
    ];
    final nombres = {...config.nombres};
    for (final t in TiempoComida.plan) {
      final n = nombres['$origen|${t.clave}'];
      for (final d in destinos) {
        if (n != null) {
          nombres['$d|${t.clave}'] = n;
        } else {
          nombres.remove('$d|${t.clave}');
        }
      }
    }
    return copiar(
      items: lista,
      config: config.copiar(nombres: nombres),
    );
  }

  /// Un día promedio: lo común + el promedio de los días propios.
  Map<String, double> get totalPromedio {
    final comunes = totalItems(items.where((i) => i.dia == null));
    final dias = items.where((i) => i.dia != null).map((i) => i.dia).toSet();
    if (dias.isEmpty) return comunes;
    final propios = totalItems(items.where((i) => i.dia != null));
    return {
      for (final k in comunes.keys)
        k: comunes[k]! + (propios[k] ?? 0) / dias.length,
    };
  }

  /// Reemplaza las comidas por las de la dieta generada (aplicarGenerado).
  PlanEditable conGenerada(DietaGenerada g) {
    final obj = ObjetivoPlan.de(g.objetivo);
    return copiar(
      objetivo: () => g.objetivo,
      kcalObjetivo: () => g.kcal.toDouble(),
      nombre: nombre.trim().isNotEmpty
          ? nombre
          : '${obj?.texto ?? 'Plan'} ${g.kcal} kcal',
      duracionSemanas: () => duracionSemanas ?? 4,
      items: g.items,
      config: ConfigPlan.desdeJson(g.config).copiar(metas: config.metas),
    );
  }

  /// Menú de [dia] para WhatsApp (enlaceWhatsApp del web).
  String mensajeWhatsApp({
    required String nombreSocio,
    required String gimnasio,
    required int dia,
  }) {
    final hoy = itemsDelDia(items, dia);
    final lineas = <String>[];
    for (final t in TiempoComida.plan) {
      final lista = hoy.where((i) => i.tiempo == t.clave).toList();
      if (lista.isEmpty) continue;
      final kcal = totalItems(lista)['kcal']!.round();
      final nombre =
          config.nombres['$dia|${t.clave}'] ?? config.nombres['0|${t.clave}'];
      final hora = horaDe(t.clave);
      lineas.add(
        '*${hora.isEmpty ? '' : '$hora '}${t.nombre}* ($kcal kcal)'
        '${nombre == null ? '' : ' — $nombre'}',
      );
      for (final i in lista) {
        lineas.add('• ${i.alimento.nombre}: ${gramosTexto(i.cantidadG)}');
      }
    }
    final primer = nombreSocio.trim().split(' ').first;
    final nombrePrimer = primer.isEmpty
        ? ''
        : ' ${primer[0].toUpperCase()}${primer.substring(1).toLowerCase()}';
    final diaTexto = (diasSemana[dia] ?? '').toLowerCase();
    return 'Hola$nombrePrimer, te escribimos de $gimnasio. Este es tu plan '
        '«$nombre» para hoy $diaTexto:\n\n${lineas.join('\n')}'
        '${notas.trim().isEmpty ? '' : '\n\n📝 ${notas.trim()}'}'
        '\n\nEl plan completo lo ves en la app del gimnasio, en Nutrición.';
  }
}

/// Número para wa.me (con 51 si es de 9 dígitos); null si no sirve.
String? telefonoWhatsApp(String? telefono) {
  var t = (telefono ?? '').replaceAll(RegExp(r'\D'), '');
  if (t.length == 9) t = '51$t';
  return t.length < 10 ? null : t;
}

/// Lo que devuelve `generar_plan`.
class DietaGenerada {
  final String objetivo;
  final int kcal;
  final Map<String, double> metas;
  final List<ItemPlan> items;
  final Map<String, dynamic> config;

  const DietaGenerada({
    required this.objetivo,
    required this.kcal,
    required this.metas,
    required this.items,
    required this.config,
  });

  factory DietaGenerada.desdeJson(Map<String, dynamic> j) {
    final metas = j['metas'] is Map ? j['metas'] as Map : const {};
    return DietaGenerada(
      objetivo: '${j['objetivo'] ?? 'mantener'}',
      kcal: _ent(metas['kcal']),
      metas: {
        for (final e in metas.entries)
          if (_numONull(e.value) != null) '${e.key}': _numONull(e.value)!,
      },
      items: [
        for (final i in (j['items'] as List?) ?? const [])
          ItemPlan.desdeJson(Map<String, dynamic>.from(i)),
      ],
      config: j['config'] is Map
          ? Map<String, dynamic>.from(j['config'])
          : const {},
    );
  }
}

// ---- Listas de la pantalla principal ---------------------------------------

/// Fila de "Clientes" (método `socios`).
class SocioNutricion {
  final int miembroId;
  final String nombre;
  final String? codigo;
  final String? imagen;
  final String? objetivo;
  final double? peso;
  final double? pesoObjetivo;
  final String? proximaEvaluacion;
  final String? planNombre;
  final String? planObjetivo;
  final double? planKcal;
  final int planItems;
  final int totalRegistros;
  final String? ultimoRegistro;
  final int diasRegistrados7;

  const SocioNutricion({
    required this.miembroId,
    required this.nombre,
    this.codigo,
    this.imagen,
    this.objetivo,
    this.peso,
    this.pesoObjetivo,
    this.proximaEvaluacion,
    this.planNombre,
    this.planObjetivo,
    this.planKcal,
    this.planItems = 0,
    this.totalRegistros = 0,
    this.ultimoRegistro,
    this.diasRegistrados7 = 0,
  });

  factory SocioNutricion.desdeJson(Map<String, dynamic> j) => SocioNutricion(
    miembroId: _ent(j['miembro_id']),
    nombre: '${j['nombre'] ?? ''}',
    codigo: _texto(j['codigo']),
    imagen: _texto(j['imagen']),
    objetivo: _texto(j['objetivo']),
    peso: _numONull(j['peso']),
    pesoObjetivo: _numONull(j['peso_objetivo']),
    proximaEvaluacion: _texto(j['proxima_evaluacion']),
    planNombre: _texto(j['plan_nombre']),
    planObjetivo: _texto(j['plan_objetivo']),
    planKcal: _numONull(j['plan_kcal']),
    planItems: _ent(j['plan_items']),
    totalRegistros: _ent(j['total_registros']),
    ultimoRegistro: _texto(j['ultimo_registro']),
    diasRegistrados7: _ent(j['dias_registrados_7']),
  );

  bool get conPlan => planNombre != null;

  /// Objetivo del plan o, si no tiene, el de su perfil.
  ObjetivoPlan? get objetivoPlan =>
      ObjetivoPlan.de(planObjetivo) ??
      (objetivo == null
          ? null
          : ObjetivoPlan.de(ObjetivoPlan.desdePerfil(objetivo)));

  /// Días desde el último registro; null si nunca registró.
  int? diasSinRegistrar(DateTime hoy) {
    final f = DateTime.tryParse(ultimoRegistro ?? '');
    if (f == null) return null;
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    return h.difference(DateTime(f.year, f.month, f.day)).inDays;
  }

  /// "Hoy", "Ayer", "Hace 5 días" o "Nunca".
  String textoRegistro(DateTime hoy) => switch (diasSinRegistrar(hoy)) {
    null => 'Nunca registró',
    <= 0 => 'Hoy',
    1 => 'Ayer',
    final n => 'Hace $n días',
  };

  /// Evaluación en los próximos 7 días (o ya vencida).
  bool evaluacionPendiente(DateTime hoy) {
    final f = DateTime.tryParse(proximaEvaluacion ?? '');
    if (f == null) return false;
    return !f.isAfter(DateTime(hoy.year, hoy.month, hoy.day + 7));
  }
}

/// Filtros de la lista de clientes.
enum FiltroSocios { todos, conPlan, sinPlan, sinRegistrar, evaluacion }

extension TextoFiltroSocios on FiltroSocios {
  String get texto => switch (this) {
    FiltroSocios.todos => 'Todos',
    FiltroSocios.conPlan => 'Con plan',
    FiltroSocios.sinPlan => 'Sin plan',
    FiltroSocios.sinRegistrar => 'Sin registrar +3 días',
    FiltroSocios.evaluacion => 'Evaluación pendiente',
  };

  bool cumple(SocioNutricion s, DateTime hoy) => switch (this) {
    FiltroSocios.todos => true,
    FiltroSocios.conPlan => s.conPlan,
    FiltroSocios.sinPlan => !s.conPlan,
    FiltroSocios.sinRegistrar => (s.diasSinRegistrar(hoy) ?? 999) > 3,
    FiltroSocios.evaluacion => s.evaluacionPendiente(hoy),
  };
}

/// Plan general (plantilla que se copia a varios socios).
class PlanGeneralResumen {
  final int id;
  final String nombre;
  final String? notas;
  final String? objetivo;
  final int? duracionSemanas;
  final double kcal;
  final double proteina;
  final double carbohidrato;
  final double grasa;
  final int items;
  final int tiempos;

  /// Días con menú propio (0 = el mismo todos los días).
  final int dias;
  final int asignados;

  const PlanGeneralResumen({
    required this.id,
    required this.nombre,
    this.notas,
    this.objetivo,
    this.duracionSemanas,
    this.kcal = 0,
    this.proteina = 0,
    this.carbohidrato = 0,
    this.grasa = 0,
    this.items = 0,
    this.tiempos = 0,
    this.dias = 0,
    this.asignados = 0,
  });

  factory PlanGeneralResumen.desdeJson(Map<String, dynamic> j) =>
      PlanGeneralResumen(
        id: _ent(j['id']),
        nombre: '${j['nombre'] ?? ''}',
        notas: _texto(j['notas']),
        objetivo: _texto(j['objetivo']),
        duracionSemanas: _numONull(j['duracion_semanas'])?.toInt(),
        kcal: _numONull(j['kcal']) ?? _numONull(j['kcal_objetivo']) ?? 0,
        proteina: _numONull(j['proteina']) ?? 0,
        carbohidrato: _numONull(j['carbohidrato']) ?? 0,
        grasa: _numONull(j['grasa']) ?? 0,
        items: _ent(j['items']),
        tiempos: _ent(j['tiempos']),
        dias: _ent(j['dias']),
        asignados: _ent(j['asignados']),
      );

  Map<String, double> get totales => {
    'kcal': kcal,
    'proteina': proteina,
    'carbohidrato': carbohidrato,
    'grasa': grasa,
  };
}

/// Socio que se elige al asignar un plan (método `buscar_miembros`).
class SocioBusqueda {
  final int miembroId;
  final String nombre;
  final String? codigo;
  final String? imagen;

  const SocioBusqueda(this.miembroId, this.nombre, {this.codigo, this.imagen});

  factory SocioBusqueda.desdeJson(Map<String, dynamic> j) => SocioBusqueda(
    _ent(j['miembro_id']),
    '${j['nombre'] ?? ''}',
    codigo: _texto(j['codigo']),
    imagen: _texto(j['imagen']),
  );
}
