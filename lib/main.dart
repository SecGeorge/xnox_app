import 'dart:async';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:xnox_app/core/database/empresa_dao.dart';
import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/core/servicios/servicio_notificaciones.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/tema/controlador_marca.dart';
import 'package:xnox_app/core/widgets/barra_estado.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/empresa/datos/directorio_gimnasios.dart';
import 'package:xnox_app/features/empresa/dominio/codigo_empresa.dart';
import 'package:xnox_app/features/empresa/dominio/entidades/empresa.dart';
import 'package:xnox_app/features/empresa/presentacion/screen/codigo_empresa_screen.dart';
import 'package:xnox_app/features/login/presentacion/screen/sesion_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es');
  // Cookie de sesión persistente en disco: mantiene la sesión (y con ella los
  // datos guardados como la sucursal) al cerrar y reabrir la app.
  await HttpService().init();
  // La tabla `empresa` guarda la URL real del gimnasio; en debug algunos
  // códigos pueden atenderse desde el servidor de desarrollo, así que ese
  // desvío se aplica aquí (en release no cambia nada).
  final empresaActiva = await EmpresaDao.instancia.activa();
  if (empresaActiva != null) {
    HttpService().aplicarRuta(
      CodigoEmpresa.rutaEnUso(empresaActiva.codigo, empresaActiva.rutaGlobal),
    );
  }
  // Si en el panel de XNOX se cambió la URL de este gimnasio, se guarda para
  // el próximo arranque. En segundo plano: no retrasa la apertura.
  if (empresaActiva != null) {
    unawaited(_sincronizarRutaConPanel(empresaActiva));
  }
  // Renueva el token de sesión (dura 30 días) para que a quien abre la app
  // seguido no se le pida entrar otra vez. También en segundo plano.
  unawaited(HttpService().intentarRecuperarSesion());
  // Colores y logo del gimnasio activo, antes del primer frame para que la
  // app no arranque con otra paleta y luego cambie.
  await ControladorMarca.instancia.cargar();
  if (kDebugMode) {
    // Qué hay guardado en la tabla `empresa` del SQLite del dispositivo.
    final filas = await EmpresaDao.instancia.volcado();
    debugPrint('[SQLITE] empresa: ${filas.length} fila(s)');
    for (final fila in filas) {
      debugPrint('[SQLITE] $fila');
    }
    debugPrint('[SQLITE] ruta API en uso: ${HttpService().rutaActual}');
  }
  // Firebase Cloud Messaging: permiso, canal de Android y token del
  // dispositivo. A propósito SIN await: el diálogo de permiso no se resuelve
  // hasta que el usuario contesta, y esperarlo dejaría la app en blanco.
  unawaited(ServicioNotificaciones().init());
  runApp(const MyApp());
}

/// Trae del panel de XNOX la URL de [empresa] y, si cambió, la guarda. Si el
/// panel no responde o no lo tiene registrado, no se toca nada.
Future<void> _sincronizarRutaConPanel(Empresa empresa) async {
  try {
    final registrado = await const DirectorioGimnasios().consultar(
      empresa.codigo,
    );
    if (registrado != null && registrado.rutaGlobal != empresa.rutaGlobal) {
      await EmpresaDao.instancia.actualizarRuta(
        empresa.id,
        registrado.rutaGlobal,
      );
    }
  } catch (_) {
    /* sin panel se sigue con la URL guardada */
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'XNOX SOFT',
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: scaffoldMessengerKey,
      debugShowCheckedModeBanner: false,
      theme: construirTema(),
      builder: (context, child) =>
          BarraEstado.sobreClaro(child: child ?? const SizedBox.shrink()),
      home: const ArranqueGate(),
    );
  }
}

/// Puerta de arranque: decide si pedir el código del gimnasio (primer
/// arranque, aún no hay empresa activa) o entrar directo al flujo de sesión.
/// HttpService().init() ya aplicó la ruta de la empresa activa antes de runApp.
class ArranqueGate extends StatefulWidget {
  const ArranqueGate({super.key});

  @override
  State<ArranqueGate> createState() => _ArranqueGateState();
}

class _ArranqueGateState extends State<ArranqueGate> {
  final Future<Empresa?> _empresa = EmpresaDao.instancia.activa();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Empresa?>(
      future: _empresa,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            backgroundColor: Colors.white,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        return snapshot.data == null
            ? const CodigoEmpresaScreen()
            : const SesionGate();
      },
    );
  }
}
