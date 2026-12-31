import 'package:flutter/material.dart';
import 'package:xnox_app/core/tema/app_tema.dart';
import 'package:xnox_app/core/widgets/diseno_app.dart';
import 'package:xnox_app/core/widgets/widgets_comunes.dart';
import 'package:xnox_app/features/cliente/datos/repositorio_eliminar_cuenta.dart';

/// "Eliminar mi cuenta": explica qué se borra, pide la contraseña y confirma.
/// Al terminar llama a [alEliminar], que cierra la sesión.
class EliminarCuentaScreen extends StatefulWidget {
  final RepositorioEliminarCuenta? repo;
  final Future<void> Function() alEliminar;

  const EliminarCuentaScreen({super.key, required this.alEliminar, this.repo});

  @override
  State<EliminarCuentaScreen> createState() => _EliminarCuentaScreenState();
}

class _EliminarCuentaScreenState extends State<EliminarCuentaScreen> {
  late final _repo = widget.repo ?? RepositorioEliminarCuenta();
  final _password = TextEditingController();
  String? _error;
  bool _enviando = false;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _eliminar() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Ingresa tu contraseña');
      return;
    }
    FocusScope.of(context).unfocus();
    final ok = await confirmarDialog(
      context,
      titulo: '¿Eliminar tu cuenta?',
      mensaje: 'Esta acción no se puede deshacer.',
      textoConfirmar: 'Eliminar',
      icono: Icons.delete_forever_rounded,
      peligro: true,
    );
    if (!ok || !mounted) return;
    setState(() {
      _error = null;
      _enviando = true;
    });
    final error = await _repo
        .eliminar(_password.text)
        .catchError((_) => 'No se pudo eliminar tu cuenta');
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _enviando = false;
        _error = error;
      });
      return;
    }
    await widget.alEliminar();
  }

  @override
  Widget build(BuildContext context) {
    return PantallaApp(
      espacioAbajo: AppEspaciado.lg,
      pie: PieBoton(
        texto: 'Eliminar mi cuenta',
        icono: Icons.delete_forever_rounded,
        cargando: _enviando,
        onPressed: _eliminar,
      ),
      children: [
        const CabeceraApp(
          titulo: 'Eliminar mi cuenta',
          subtitulo: 'Borra tu cuenta y tus datos personales',
        ),
        const SizedBox(height: AppEspaciado.md + 4),
        const TarjetaPlana(
          child: Text(
            'Se eliminan tu acceso a la app, tus datos personales y de '
            'contacto, tu foto, tus medidas, tu entrenamiento, tu nutrición y '
            'tu huella o rostro si los registraste.\n\n'
            'El gimnasio conserva los comprobantes de pago el tiempo que exige '
            'la ley. Eliminar la cuenta no cancela tu contrato de membresía ni '
            'genera devoluciones: eso se gestiona en recepción.',
            style: TextStyle(height: 1.45),
          ),
        ),
        const SizedBox(height: AppEspaciado.md),
        TextField(
          controller: _password,
          obscureText: true,
          enabled: !_enviando,
          decoration: InputDecoration(
            labelText: 'Tu contraseña',
            prefixIcon: const Icon(Icons.lock_outline_rounded),
            errorText: _error,
            errorMaxLines: 3,
          ),
        ),
      ],
    );
  }
}
