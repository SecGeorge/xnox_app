import 'package:shared_preferences/shared_preferences.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/miembros/dominio/entidades/registro_miembro.dart';
import 'package:xnox_app/features/ventas/dominio/entidades/tipo_pago.dart';

/// Alta de socios desde la app del personal. Usa exactamente los endpoints
/// del panel web (Miembros › Nuevo, Realizar pago y el biométrico), así las
/// validaciones del backend, la caja, el plan y los comprobantes son los
/// mismos en ambos lados. No hay nada propio de la app en el backend.
class RepositorioRegistroMiembro {
  final HttpService _http;

  RepositorioRegistroMiembro([HttpService? http])
    : _http = http ?? HttpService();

  static const _biometrico = 'biometrico.php';

  Future<int> sucursalId() async {
    final prefs = await SharedPreferences.getInstance();
    return int.tryParse(prefs.getString('idSucursal') ?? '') ?? 0;
  }

  Future<int?> usuarioId() async {
    final prefs = await SharedPreferences.getInstance();
    return int.tryParse(prefs.getString('idUsuario') ?? '');
  }

  List<Map<String, dynamic>> _filas(dynamic r) {
    final lista = r is List ? r : (r is Map ? r['datos'] : null);
    if (lista is! List) return const [];
    return lista
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  String? _error(dynamic r) =>
      r is Map && r['error'] != null ? r['error'].toString() : null;

  // ------------------------------------------------------------ Formulario

  /// ¿El plan de XNOX admite más personas? null si no se pudo consultar.
  Future<EstadoPlan?> estadoPlan() async {
    final r = await _http.obtenerConDatos({'metodo': 'obtener'}, 'plan.php');
    return r is Map && r['error'] == null
        ? EstadoPlan.fromJson(Map<String, dynamic>.from(r))
        : null;
  }

  /// ¿Hay un turno de caja abierto? Ante un error de red se asume que sí,
  /// como el web (`consultarCajaAbierta`): el backend vuelve a decidir.
  Future<bool> cajaAbierta() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'caja_abierta',
      'sucursal_id': await sucursalId(),
      'usuario_id': await usuarioId(),
    }, 'caja.php');
    if (r is! Map || r['sin_conexion'] == true || r['error'] != null) {
      return true;
    }
    return r['abierta'] == true;
  }

  Future<List<SesionCaja>> cajasAbiertas() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'sesiones_abiertas',
      'sucursal_id': await sucursalId(),
      'usuario_id': await usuarioId(),
    }, 'caja.php');
    return _filas(r).map(SesionCaja.fromJson).toList();
  }

  Future<List<Urbanizacion>> urbanizaciones() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'listar',
      'sucursal_id': await sucursalId(),
    }, 'urbanizaciones.php');
    return _filas(r).map(Urbanizacion.fromJson).toList();
  }

  /// Asesores de la sede y si el rol obliga a elegir uno. Si el backend aún
  /// no tiene el módulo, el campo simplemente no sale (como en el web).
  Future<(List<Asesor>, ReglasAsesor)> asesoresCliente() async {
    final resultados = await Future.wait([
      _http.obtenerConDatos({
        'metodo': 'asesor_usuarios',
        'sucursal_id': await sucursalId(),
      }, 'asesor_clientes.php'),
      _http.obtenerConDatos({
        'metodo': 'asesor_reglas',
        'usuario_id': await usuarioId(),
      }, 'asesor_clientes.php'),
    ]);
    final reglas = resultados[1];
    return (
      _filas(resultados[0]).map(Asesor.fromJson).toList(),
      reglas is Map && reglas['error'] == null
          ? ReglasAsesor.fromJson(Map<String, dynamic>.from(reglas))
          : const ReglasAsesor(),
    );
  }

  Future<CodigoExistente?> verificarCodigo(String codigo) async {
    final buscado = codigo.trim();
    if (buscado.isEmpty) return null;
    final r = await _http.obtenerConDatos({
      'metodo': 'verificar_codigo',
      'codigo': buscado,
    }, 'miembros.php');
    return CodigoExistente.desde(r);
  }

  /// Datos de la persona por DNI (tabla de clientes o RENIEC). null si no existe.
  Future<PersonaDni?> buscarDni(String dni) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'get_dni',
      'cliente': {'dni': dni.trim(), 'usuario_creacion': await usuarioId()},
    }, 'clientes.php');
    if (r is! Map || r['success'] != true) return null;
    final filas = _filas(r);
    return filas.isEmpty ? null : PersonaDni.fromJson(filas.first);
  }

  /// Razón social y dirección de una empresa por RUC.
  Future<({String razonSocial, String direccion})?> buscarRuc(
    String ruc,
  ) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'get_ruc',
      'cliente': {'ruc': ruc, 'usuario_creacion': await usuarioId()},
    }, 'clientes.php');
    if (r is! Map || r['success'] != true) return null;
    final filas = _filas(r);
    if (filas.isEmpty) return null;
    return (
      razonSocial: filas.first['razon_social']?.toString() ?? '',
      direccion: filas.first['direccion']?.toString() ?? '',
    );
  }

  Future<ResultadoRegistro> registrar(FormularioMiembro f) async {
    final r = await _http.registrar({
      'metodo': 'registrar',
      'miembro': f.aPayload(
        sucursalId: await sucursalId(),
        usuarioId: await usuarioId(),
      ),
    }, 'miembros.php');
    return ResultadoRegistro.desde(r);
  }

  // ----------------------------------------------------------------- Cobro

  Future<List<MembresiaVenta>> membresias() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'get_activas',
      'sucursal_id': await sucursalId(),
    }, 'membresias.php');
    return _filas(r).map(MembresiaVenta.fromJson).toList();
  }

  Future<List<TipoPago>> tiposPago() async {
    final r = await _http.obtenerConDatos({'metodo': 'get'}, 'tipo_pago.php');
    return _filas(r).map(TipoPago.fromJson).toList();
  }

  Future<InfoMatricula?> matricula(int miembroId) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'matricula_info',
      'sucursal_id': await sucursalId(),
      'miembro_id': miembroId,
    }, 'contratos.php');
    return InfoMatricula.desde(r);
  }

  Future<List<GrupoClase>> clasesSede() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'listar',
      'sucursal_id': await sucursalId(),
    }, 'clases.php');
    return _filas(r).map(GrupoClase.fromJson).toList();
  }

  Future<EstadoGrupo?> validarGrupo({
    required int claseId,
    required int miembroId,
    required String fecha,
  }) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'grupo_validar',
      'clase_id': claseId,
      'miembro_id': miembroId,
      'fecha': fecha,
      'sucursal_id': await sucursalId(),
    }, 'clases.php');
    return r is Map && r['error'] == null
        ? EstadoGrupo.fromJson(Map<String, dynamic>.from(r))
        : null;
  }

  Future<List<MiembroBusqueda>> buscarMiembros(String texto) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'obtener_nombre_matricula',
      'busqueda': texto,
    }, 'miembros.php');
    return _filas(r).map(MiembroBusqueda.fromJson).toList();
  }

  Future<SugerenciaAsesor?> sugerenciaAsesor(int miembroId) async {
    final r = await _http.obtenerConDatos({
      'metodo': 'atribucion_sugerencia',
      'miembro_id': miembroId,
      'sucursal_id': await sucursalId(),
    }, 'atribucion.php');
    return r is Map && r['error'] == null
        ? SugerenciaAsesor.fromJson(Map<String, dynamic>.from(r))
        : null;
  }

  Future<List<Asesor>> asesoresVenta() async {
    final r = await _http.obtenerConDatos({
      'metodo': 'atribucion_usuarios',
      'sucursal_id': await sucursalId(),
    }, 'atribucion.php');
    return _filas(r).map(Asesor.fromJson).toList();
  }

  /// contratos.php `crear`: el mismo payload que `RealizarPago.realizarPago()`.
  Future<ResultadoCobro> cobrar(Map<String, dynamic> pago) async {
    final r = await _http.registrar({
      'metodo': 'crear',
      'pago': {
        ...pago,
        'idUsuario': (await usuarioId())?.toString(),
        'sucursal_id': await sucursalId(),
      },
    }, 'contratos.php');
    return ResultadoCobro.desde(r);
  }

  // ------------------------------------------------------------ Biométrico

  /// Equipos activos de la sede que pueden pedir la huella a distancia, con
  /// lo que sabe hacer cada uno.
  Future<List<(EquipoBiometrico, CapacidadesDriver)>> equiposBiometricos() async {
    final resultados = await Future.wait([
      _http.obtenerConDatos({'metodo': 'drivers'}, _biometrico),
      _http.obtenerConDatos({
        'metodo': 'listar',
        'sucursal_id': await sucursalId(),
      }, _biometrico),
    ]);
    final capacidades = <String, CapacidadesDriver>{
      for (final d in _filas(resultados[0]))
        d['clave'].toString(): d['capacidades'] is Map
            ? CapacidadesDriver.fromJson(
                Map<String, dynamic>.from(d['capacidades']),
              )
            : const CapacidadesDriver(),
    };
    return [
      for (final e in _filas(resultados[1]).map(EquipoBiometrico.fromJson))
        if (e.estado == 1 && (capacidades[e.driver]?.enrolarRemoto ?? false))
          (e, capacidades[e.driver]!),
    ];
  }

  /// Con control de acceso, primero se carga en el equipo a quien acaba de
  /// pagar (la orden de alta va antes que la de la huella). Devuelve lo que
  /// ya tiene cada socio: { miembro_id: (huella, rostro) }.
  Future<Map<int, ({bool huella, bool rostro})>> prepararEquipo(
    EquipoBiometrico equipo,
  ) async {
    final sucursal = await sucursalId();
    final usuario = await usuarioId();
    if (equipo.controlAcceso) {
      await _http.registrar({
        'metodo': 'sincronizar',
        'sucursal_id': sucursal,
        'usuario_id': usuario,
        'dispositivo_id': equipo.id,
      }, _biometrico);
    }
    final r = await _http.obtenerConDatos({
      'metodo': 'usuarios',
      'sucursal_id': sucursal,
      'dispositivo_id': equipo.id,
    }, _biometrico);
    final mapa = <int, ({bool huella, bool rostro})>{};
    for (final u in _filas(r)) {
      final miembro = int.tryParse(u['miembro_id']?.toString() ?? '');
      final esPersonal = (u['entrenador_id']?.toString() ?? '').isNotEmpty;
      if (miembro == null || esPersonal) continue;
      mapa[miembro] = (
        huella: (int.tryParse(u['huellas']?.toString() ?? '') ?? 0) > 0,
        rostro: (int.tryParse(u['rostros']?.toString() ?? '') ?? 0) > 0,
      );
    }
    return mapa;
  }

  /// Le pide al equipo que capture la huella (dedo 6, como el web) o el
  /// rostro. Devuelve el error o null si la orden quedó en cola.
  Future<String?> enrolar({
    required EquipoBiometrico equipo,
    required int miembroId,
    required bool rostro,
  }) async {
    final r = await _http.registrar({
      'metodo': 'accion',
      'sucursal_id': await sucursalId(),
      'usuario_id': await usuarioId(),
      'dispositivo_id': equipo.id,
      'accion': rostro ? 'enrolar_rostro' : 'enrolar_huella',
      'dedo': 6,
      'miembro_id': miembroId,
    }, _biometrico);
    if (r == null || r == false) {
      return 'No se pudo pedir ${rostro ? 'el rostro' : 'la huella'}';
    }
    return _error(r);
  }
}
