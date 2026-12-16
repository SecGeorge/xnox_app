import 'package:xnox_app/core/network/http_service.dart';
import 'package:xnox_app/features/notificaciones/datos/repositorios/repositorio_notificaciones_impl.dart';
import 'package:xnox_app/features/notificaciones/dominio/entidades/notificacion.dart';
import 'package:xnox_app/features/notificaciones/dominio/repositorios/repositorio_notificaciones.dart';

class ControladorNotificaciones {
  final RepositorioNotificaciones _repositorio;

  ControladorNotificaciones()
    : _repositorio = RepositorioNotificacionesImpl(HttpService());

  /// Los de autorregistro van siempre primero (un cliente esperando para
  /// entrar); el resto conserva el orden del servidor. List.sort de Dart no es
  /// estable, por eso se separa en dos listas.
  Future<List<Notificacion>> obtener() async {
    final lista = await _repositorio.obtener();
    return [
      ...lista.where((n) => n.tipo == TipoNotificacion.autoregistro),
      ...lista.where((n) => n.tipo != TipoNotificacion.autoregistro),
    ];
  }

  Future<void> marcarLeido(int id) => _repositorio.marcarLeido(id);

  /// Crea una notificación y la envía por push. Solo para administradores.
  Future<bool> crear({
    required String titulo,
    required String mensaje,
    required int tipoEnvio,
    int? miembroId,
  }) => _repositorio.crear(
    titulo: titulo,
    mensaje: mensaje,
    tipoEnvio: tipoEnvio,
    miembroId: miembroId,
  );
}
