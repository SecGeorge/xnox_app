/// Datos que maneja el alta de un socio desde la app del personal: el
/// formulario (igual que FormMiembro.vue), el cobro de la membresía (igual
/// que RealizarPago.vue) y el biométrico (RegistrarBiometricoPago.vue).
library;

int _entero(dynamic v) => int.tryParse(v?.toString() ?? '') ?? 0;
int? _enteroONulo(dynamic v) => int.tryParse(v?.toString() ?? '');
double _decimal(dynamic v) => double.tryParse(v?.toString() ?? '') ?? 0;
String _texto(dynamic v) => v?.toString() ?? '';

/// Lo que se escribe en el formulario de miembro. Los textos ya van en
/// MAYÚSCULAS (el web los convierte al escribir).
class FormularioMiembro {
  String codigo = '';
  String nombre = '';
  String apellidoPaterno = '';
  String apellidoMaterno = '';
  String telefono = '';
  String direccion = '';

  /// YYYY-MM-DD o null (opcional).
  String? fechaNacimiento;

  /// 'M' o 'F'.
  String? genero;

  bool sufreEnfermedad = false;
  bool tieneSeguro = false;
  String enfermedad = '';
  String institucion = '';
  String nombreContacto = '';
  String telefonoContacto = '';

  /// Foto como `data:image/jpeg;base64,...` o null (el backend pone la de por defecto).
  String? imagen;

  /// Urbanización elegida de la lista (id) o escrita a mano (nombre nuevo).
  int? urbanizacionId;
  String urbanizacionNombre = '';

  int? asesorClienteId;

  String get nombreCompleto => [
    nombre,
    apellidoPaterno,
    apellidoMaterno,
  ].where((p) => p.trim().isNotEmpty).join(' ').trim();

  /// Mismo objeto `miembro` que arma FormMiembro.vue + NuevoMiembro.vue.
  Map<String, dynamic> aPayload({
    required int sucursalId,
    required int? usuarioId,
  }) => {
    'codigo': codigo.trim(),
    'nombre': nombre.trim(),
    'apellidoPaterno': apellidoPaterno.trim(),
    'apellidoMaterno': apellidoMaterno.trim(),
    'telefono': telefono.trim(),
    'direccion': direccion.trim(),
    'fecha_nacimiento': fechaNacimiento,
    'genero': genero,
    'sufreEnfermedad': sufreEnfermedad,
    'tieneSeguro': tieneSeguro,
    'enfermedad': enfermedad.trim(),
    'institucion': institucion.trim(),
    'nombreContacto': nombreContacto.trim(),
    'telefonoContacto': telefonoContacto.trim(),
    'imagen': imagen,
    'urbanizacion_id': urbanizacionId,
    'urbanizacion_nombre': urbanizacionId == null
        ? urbanizacionNombre.trim().toUpperCase()
        : '',
    'asesor_cliente_id': asesorClienteId,
    'usuario_id': usuarioId,
    'sucursal_id': sucursalId,
  };
}

/// Miembro que ya ocupa un código (miembros.php `verificar_codigo`).
class CodigoExistente {
  final int? id;
  final String matricula;
  final String nombreCompleto;
  final String mensaje;

  /// 3 = su membresía está vencida: el backend lo reutiliza para renovar.
  final int estado;

  const CodigoExistente({
    required this.id,
    required this.matricula,
    required this.nombreCompleto,
    required this.mensaje,
    required this.estado,
  });

  bool get esRenovable => estado == 3;

  static CodigoExistente? desde(dynamic r) {
    if (r is! Map || r['existe'] != true) return null;
    return CodigoExistente(
      id: _enteroONulo(r['miembro_existente_id'] ?? r['id']),
      matricula: _texto(r['matricula_existente'] ?? r['matricula']),
      nombreCompleto: _texto(r['nombre_completo']),
      mensaje: _texto(r['voit_message']),
      estado: _entero(r['voit_exito']),
    );
  }
}

/// Datos de la persona en RENIEC (clientes.php `get_dni`).
class PersonaDni {
  final String dni;
  final String nombres;
  final String apellidoPaterno;
  final String apellidoMaterno;

  const PersonaDni({
    required this.dni,
    required this.nombres,
    required this.apellidoPaterno,
    required this.apellidoMaterno,
  });

  String get nombreCompleto => [
    nombres,
    apellidoPaterno,
    apellidoMaterno,
  ].where((p) => p.trim().isNotEmpty).join(' ');

  factory PersonaDni.fromJson(Map<String, dynamic> j) => PersonaDni(
    dni: _texto(j['dni']),
    nombres: _texto(j['nombres']).toUpperCase(),
    apellidoPaterno: _texto(j['apellido_paterno']).toUpperCase(),
    apellidoMaterno: _texto(j['apellido_materno']).toUpperCase(),
  );
}

class Urbanizacion {
  final int id;
  final String nombre;
  final String distrito;

  const Urbanizacion({
    required this.id,
    required this.nombre,
    required this.distrito,
  });

  factory Urbanizacion.fromJson(Map<String, dynamic> j) => Urbanizacion(
    id: _entero(j['id']),
    nombre: _texto(j['nombre']),
    distrito: _texto(j['distrito']),
  );
}

/// Usuario que puede quedar como asesor (del cliente o de la venta).
class Asesor {
  final int id;
  final String nombre;
  final String dni;
  final String usuario;

  const Asesor({
    required this.id,
    required this.nombre,
    required this.dni,
    required this.usuario,
  });

  /// "Nombre · DNI 12345678", como `textoAsesor` del web.
  String get texto => dni.isEmpty ? nombre : '$nombre · DNI $dni';

  factory Asesor.fromJson(Map<String, dynamic> j) => Asesor(
    id: _entero(j['id']),
    nombre: _texto(j['nombre']),
    dni: _texto(j['dni']),
    usuario: _texto(j['usuario']),
  );
}

/// asesor_clientes.php `asesor_reglas`.
class ReglasAsesor {
  final bool obligatorio;
  final bool esAsesor;

  const ReglasAsesor({this.obligatorio = false, this.esAsesor = false});

  factory ReglasAsesor.fromJson(Map<String, dynamic> j) => ReglasAsesor(
    obligatorio: j['obligatorio'] == true,
    esAsesor: j['es_asesor'] == true,
  );
}

/// plan.php `obtener`: si el plan de XNOX ya no admite más personas.
class EstadoPlan {
  final String? mensajeSinCupo;
  final bool cercaDelLimite;
  final int registrados;
  final int? limite;

  const EstadoPlan({
    this.mensajeSinCupo,
    this.cercaDelLimite = false,
    this.registrados = 0,
    this.limite,
  });

  factory EstadoPlan.fromJson(Map<String, dynamic> j) => EstadoPlan(
    mensajeSinCupo: (j['mensaje_sin_cupo']?.toString().trim().isEmpty ?? true)
        ? null
        : j['mensaje_sin_cupo'].toString(),
    cercaDelLimite: j['cerca_del_limite'] == true,
    registrados: _entero(j['miembros_registrados']),
    limite: _enteroONulo(j['limite_miembros']),
  );
}

/// Respuesta de miembros.php `registrar`.
class ResultadoRegistro {
  final bool exito;
  final int? id;
  final String matricula;
  final String mensaje;

  /// El código era de un socio con la membresía vencida: no se creó otro,
  /// se reutiliza ese (voit_exito 3).
  final bool reutilizado;

  /// Falló porque el plan de XNOX llegó a su límite de personas.
  final bool planLleno;

  const ResultadoRegistro({
    required this.exito,
    this.id,
    this.matricula = '',
    this.mensaje = '',
    this.reutilizado = false,
    this.planLleno = false,
  });

  factory ResultadoRegistro.desde(dynamic r) {
    if (r is! Map) {
      return const ResultadoRegistro(
        exito: false,
        mensaje: 'Ocurrió un error al registrar el miembro.',
      );
    }
    final estado = _enteroONulo(r['voit_exito']);
    final id = _enteroONulo(r['id'] ?? r['miembro_existente_id']);
    if (estado == 3 && id != null) {
      return ResultadoRegistro(
        exito: true,
        id: id,
        matricula: _texto(r['matricula'] ?? r['matricula_existente']),
        mensaje: _texto(r['voit_message']),
        reutilizado: true,
      );
    }
    if (estado == 0 || id == null) {
      return ResultadoRegistro(
        exito: false,
        mensaje: _texto(
          r['voit_message'] ??
              r['error'] ??
              'Ocurrió un error al registrar el miembro.',
        ),
        planLleno: r['voit_plan_lleno'] == true,
      );
    }
    return ResultadoRegistro(
      exito: true,
      id: id,
      matricula: _texto(r['matricula']),
    );
  }
}

/// Socio recién registrado (o reutilizado) listo para cobrarle.
class MiembroRegistrado {
  final int id;
  final String matricula;
  final String nombre;
  final String codigo;

  const MiembroRegistrado({
    required this.id,
    required this.matricula,
    required this.nombre,
    required this.codigo,
  });
}

// ------------------------------------------------------------------ Cobro

/// membresias.php `get_activas`.
class MembresiaVenta {
  final int id;
  final String nombre;
  final double precio;
  final double? precioMinimo;
  final int duracion;
  final int duracionDias;
  final int personasPorPago;
  final int? disciplinaId;

  const MembresiaVenta({
    required this.id,
    required this.nombre,
    required this.precio,
    this.precioMinimo,
    this.duracion = 0,
    this.duracionDias = 0,
    this.personasPorPago = 1,
    this.disciplinaId,
  });

  /// Acompañantes que entran con el mismo pago (2x1 = 1).
  int get cuposAcompanantes => personasPorPago > 1 ? personasPorPago - 1 : 0;

  bool get esDisciplina => (disciplinaId ?? 0) > 0;

  factory MembresiaVenta.fromJson(Map<String, dynamic> j) {
    final minimo = _decimal(j['precio_minimo']);
    return MembresiaVenta(
      id: _entero(j['id']),
      nombre: _texto(j['nombre']).trim(),
      precio: _decimal(j['precio']),
      precioMinimo: minimo > 0 ? minimo : null,
      duracion: _entero(j['duracion']),
      duracionDias: _entero(j['duracion_dias']),
      personasPorPago: _entero(j['personas_por_pago']) < 1
          ? 1
          : _entero(j['personas_por_pago']),
      disciplinaId: _enteroONulo(j['disciplina_id']),
    );
  }
}

/// Grupo fijo de una disciplina (clases.php `listar`, modalidad 2).
class GrupoClase {
  final int id;
  final String nombre;
  final String color;
  final int estado;
  final int modalidad;
  final List<int> membresias;
  final List<({int dia, String inicio, String fin})> horarios;

  const GrupoClase({
    required this.id,
    required this.nombre,
    required this.color,
    required this.estado,
    required this.modalidad,
    required this.membresias,
    required this.horarios,
  });

  bool incluyePlan(int membresiaId) =>
      modalidad == 2 && estado != 0 && membresias.contains(membresiaId);

  /// "Lun, Mié 10:00–13:00 · Vie 18:00–19:00".
  String get textoHorario {
    const dias = ['', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
    final bloques = <String, List<int>>{};
    for (final h in horarios) {
      bloques.putIfAbsent('${h.inicio}–${h.fin}', () => []).add(h.dia);
    }
    return bloques.entries
        .map((e) {
          final d = (e.value..sort())
              .map((n) => n >= 1 && n <= 7 ? dias[n] : '?')
              .join(', ');
          return '$d ${e.key}';
        })
        .join(' · ');
  }

  factory GrupoClase.fromJson(Map<String, dynamic> j) => GrupoClase(
    id: _entero(j['id']),
    nombre: _texto(j['nombre']),
    color: _texto(j['color']),
    // Sin la columna, el web la trata como activa (Number(undefined) !== 0).
    estado: j['estado'] == null ? 1 : _entero(j['estado']),
    modalidad: _entero(j['modalidad']),
    membresias: (j['membresias'] is List)
        ? (j['membresias'] as List).map(_entero).toList()
        : const [],
    horarios: (j['horarios'] is List)
        ? (j['horarios'] as List)
              .whereType<Map>()
              .map(
                (h) => (
                  dia: _entero(h['dia_semana']),
                  inicio: _texto(h['hora_inicio']),
                  fin: _texto(h['hora_fin']),
                ),
              )
              .toList()
        : const [],
  );
}

/// clases.php `grupo_validar`: cupo y si el socio encaja en el grupo.
class EstadoGrupo {
  final bool lleno;
  final bool yaAlumno;
  final int? cuposLibres;
  final List<String> avisos;

  const EstadoGrupo({
    this.lleno = false,
    this.yaAlumno = false,
    this.cuposLibres,
    this.avisos = const [],
  });

  factory EstadoGrupo.fromJson(Map<String, dynamic> j) => EstadoGrupo(
    lleno: j['lleno'] == true || j['lleno'] == 1,
    yaAlumno: j['ya_alumno'] == true || j['ya_alumno'] == 1,
    cuposLibres: _enteroONulo(j['cupos_libres']),
    avisos: (j['avisos'] is List)
        ? (j['avisos'] as List).map((a) => a.toString()).toList()
        : const [],
  );
}

/// contratos.php `matricula_info`: matrícula de la sede (null = no se ofrece).
class InfoMatricula {
  final double precio;
  final double saldo;
  final int vigenciaMeses;
  final bool sugerir;
  final bool reingreso;
  final int reingresoMeses;
  final String? ultimoFin;
  final String? vence;
  final String? fechaPagada;
  final bool esNuevo;

  const InfoMatricula({
    required this.precio,
    this.saldo = 0,
    this.vigenciaMeses = 0,
    this.sugerir = false,
    this.reingreso = false,
    this.reingresoMeses = 0,
    this.ultimoFin,
    this.vence,
    this.fechaPagada,
    this.esNuevo = false,
  });

  /// Con saldo pendiente se cobra lo que falta, no una matrícula nueva.
  double get montoSugerido => saldo > 0 ? saldo : precio;

  String get etiqueta {
    if (vigenciaMeses == 12) return '¿Cobrar matrícula anual?';
    return vigenciaMeses > 0
        ? '¿Cobrar matrícula de $vigenciaMeses meses?'
        : '¿Cobrar matrícula?';
  }

  String get nota {
    String corta(String f) {
      final p = f.substring(0, f.length < 10 ? f.length : 10).split('-');
      return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : f;
    }

    if (saldo > 0) {
      return 'Debe S/ ${saldo.toStringAsFixed(2)} de su matrícula';
    }
    if (reingreso && ultimoFin != null) {
      return 'Regresa tras más de $reingresoMeses meses: su membresía venció el ${corta(ultimoFin!)}';
    }
    if (vence != null) {
      return sugerir
          ? 'Venció el ${corta(vence!)}'
          : 'Vigente, vence el ${corta(vence!)}';
    }
    if (fechaPagada != null) return 'Ya la pagó el ${corta(fechaPagada!)}';
    if (esNuevo) return 'Socio nuevo';
    return sugerir
        ? 'No tiene matrícula registrada'
        : 'Renovación: normalmente no se cobra';
  }

  static InfoMatricula? desde(dynamic j) {
    if (j is! Map || j['servicio_id'] == null) return null;
    String? f(dynamic v) =>
        (v == null || v.toString().isEmpty) ? null : v.toString();
    return InfoMatricula(
      precio: _decimal(j['precio']),
      saldo: _decimal(j['saldo']),
      vigenciaMeses: _entero(j['vigencia_meses']),
      sugerir: _entero(j['sugerir']) == 1,
      reingreso: _entero(j['reingreso']) == 1,
      reingresoMeses: _entero(j['reingreso_meses']),
      ultimoFin: f(j['ultimo_fin']),
      vence: f(j['vence']),
      fechaPagada: f(j['fecha_pagada']),
      esNuevo: _entero(j['es_nuevo']) == 1,
    );
  }
}

/// atribucion.php `atribucion_sugerencia`: a quién atribuye el CRM la venta.
class SugerenciaAsesor {
  final bool aplica;
  final int? asesorId;
  final String asesorNombre;

  const SugerenciaAsesor({
    this.aplica = false,
    this.asesorId,
    this.asesorNombre = '',
  });

  /// Asesor que pone el CRM (regla activa y dentro del plazo), si hay.
  int? get asesorCrm => aplica && (asesorId ?? 0) > 0 ? asesorId : null;

  factory SugerenciaAsesor.fromJson(Map<String, dynamic> j) => SugerenciaAsesor(
    aplica: j['aplica'] == true,
    asesorId: _enteroONulo(j['asesor_id']),
    asesorNombre: _texto(j['asesor_nombre']),
  );
}

/// Socio que se puede elegir como acompañante (miembros.php `obtener_nombre_matricula`).
class MiembroBusqueda {
  final int id;
  final String nombre;
  final String codigo;

  const MiembroBusqueda({
    required this.id,
    required this.nombre,
    required this.codigo,
  });

  factory MiembroBusqueda.fromJson(Map<String, dynamic> j) => MiembroBusqueda(
    id: _entero(j['id']),
    nombre: [
      _texto(j['nombre']),
      _texto(j['apellidoPaterno']),
      _texto(j['apellidoMaterno']),
    ].where((p) => p.trim().isNotEmpty).join(' ').trim(),
    codigo: _texto(j['codigo']),
  );
}

/// Comprobante que se emite con el cobro: '03' boleta, '01' factura, 'NV' ticket.
class DatosComprobante {
  String tipo = '03';
  String dni = '';
  String nombre = '';
  String ruc = '';
  String razonSocial = '';
  String direccion = '';

  bool get esFactura => tipo == '01';

  /// Mismo objeto que `SelectorComprobante.construir()` del web.
  Map<String, dynamic> aPayload() => esFactura
      ? {
          'tipo_documento': '01',
          'cliente': {
            'num_doc': ruc,
            'razon_social': razonSocial.trim(),
            'direccion': direccion.trim(),
          },
        }
      : {
          'tipo_documento': tipo == 'NV' ? 'NV' : '03',
          'cliente': {
            'num_doc': dni,
            'razon_social': nombre.trim(),
            'direccion': '',
          },
        };
}

/// Respuesta de contratos.php `crear`.
class ResultadoCobro {
  final bool exito;
  final String mensaje;
  final String comprobanteNumero;
  final String comprobanteMensaje;

  const ResultadoCobro({
    required this.exito,
    this.mensaje = '',
    this.comprobanteNumero = '',
    this.comprobanteMensaje = '',
  });

  factory ResultadoCobro.desde(dynamic r) {
    if (r == null || r == false) {
      return const ResultadoCobro(
        exito: false,
        mensaje: 'No se pudo registrar el pago',
      );
    }
    if (r is Map &&
        (r['error'] != null || r['success'] == false || r['warning'] != null)) {
      return ResultadoCobro(
        exito: false,
        mensaje: _texto(
          r['error'] ?? r['mensaje'] ?? 'No se pudo registrar el pago',
        ),
      );
    }
    final filas = r is List ? r : (r is Map ? r['datos'] : null);
    final fila = (filas is List && filas.isNotEmpty && filas.first is Map)
        ? filas.first as Map
        : null;
    final comp = fila?['comprobante'];
    String numero = '';
    String mensaje = '';
    var tieneId = false;
    if (comp is Map) {
      final interno = comp['comprobante'];
      tieneId =
          comp['comprobante_id'] != null ||
          (interno is Map && interno['id'] != null);
      numero = _texto(
        comp['numero'] ?? (interno is Map ? interno['numero'] : null),
      );
      mensaje = _texto(comp['mensaje']);
    }
    return ResultadoCobro(
      exito: true,
      comprobanteNumero: tieneId ? numero : '',
      comprobanteMensaje: tieneId
          ? ''
          : (mensaje.isNotEmpty
                ? mensaje
                : 'El pago se registró, pero no se generó un comprobante para imprimir.'),
    );
  }
}

// -------------------------------------------------------------- Biométrico

/// Equipo biométrico de la sede (biometrico.php `listar`).
class EquipoBiometrico {
  final int id;
  final String nombre;
  final String driver;
  final int estado;
  final bool controlAcceso;
  final bool enLinea;

  const EquipoBiometrico({
    required this.id,
    required this.nombre,
    required this.driver,
    required this.estado,
    required this.controlAcceso,
    required this.enLinea,
  });

  factory EquipoBiometrico.fromJson(Map<String, dynamic> j) => EquipoBiometrico(
    id: _entero(j['id']),
    nombre: _texto(j['nombre']),
    driver: _texto(j['driver']),
    estado: _entero(j['estado']),
    controlAcceso: _entero(j['control_acceso']) == 1,
    enLinea: _entero(j['en_linea']) == 1,
  );
}

/// Lo que sabe hacer cada tipo de equipo (biometrico.php `drivers`).
class CapacidadesDriver {
  final bool enrolarRemoto;

  /// El web oculta el botón de rostro solo si el driver dice `rostro: false`.
  final bool rostro;

  const CapacidadesDriver({this.enrolarRemoto = false, this.rostro = true});

  factory CapacidadesDriver.fromJson(Map<String, dynamic> j) =>
      CapacidadesDriver(
        enrolarRemoto: j['enrolar_remoto'] == true,
        rostro: j['rostro'] != false,
      );
}

/// Persona a la que se le puede pedir huella o rostro tras el cobro.
class PersonaBiometrico {
  final int miembroId;
  final String nombre;

  const PersonaBiometrico({required this.miembroId, required this.nombre});
}
