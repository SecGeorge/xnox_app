import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Acceso a la base de datos local SQLite (offline) de la app.
///
/// Aquí viven las rutinas del cliente y la copia sincronizada de las rutinas
/// sugeridas del administrador, junto con el historial de marcas que alimenta
/// los reportes de avance. Las rutinas del cliente y las marcas se suben al
/// backend; aquí quedan para usarlas sin internet.
class BaseDatosLocal {
  BaseDatosLocal._interno();
  static final BaseDatosLocal instancia = BaseDatosLocal._interno();

  static const _nombreArchivo = 'xnox_app.db';
  static const _version = 22;

  /// Código de la empresa de desarrollo que se sembraba mientras se trabajaba
  /// contra el servidor local. Ya no se siembra: la migración v5 la borra.
  static const String _codigoEmpresaDesarrollo = 'local';

  /// Gimnasios ya conocidos, con su URL exacta. Se siembran inactivos: no se
  /// eligen de una lista, solo sirven para que al escribir uno de estos códigos
  /// la app use la URL guardada en vez de armarla desde el subdominio. Un
  /// código que no esté aquí se guarda solo cuando el usuario lo escribe.
  /// `codigo_backend` es el código que ese servidor reconoce en las peticiones
  /// (su constante `CODIGO_GIMNASIO`). Cada gimnasio se configura con el mismo
  /// código que escribe el usuario, así que se siembra igual; el arranque lo
  /// confirma contra el servidor y corrige el valor si allí es otro.
  static const List<Map<String, String>> codigosConocidos = [
    {
      'codigo': 'PASSIONFIT',
      'nombre': 'Passion Fit',
      'ruta_global': 'https://passionfit.xnoxsoft.es/api/',
      'codigo_backend': 'PASSIONFIT',
    },
    {
      'codigo': 'OXYGEENFIT',
      'nombre': 'Oxygeen Fit',
      'ruta_global': 'https://oxygeenfit.xnoxsoft.es/api/',
      'codigo_backend': 'OXYGEENFIT',
    },
    {
      'codigo': 'VICTORGYM',
      'nombre': 'Victor Gym',
      'ruta_global': 'https://victorgym.xnoxsoft.es/api/',
      'codigo_backend': 'VICTORGYM',
    },
    {
      'codigo': 'XNONX',
      'nombre': 'Xnonx',
      'ruta_global': 'https://xnonx.xnoxsoft.es/api/',
      'codigo_backend': 'XNONX',
    },
    {
      'codigo': 'PEGASOFIT',
      'nombre': 'Pegaso Fit',
      'ruta_global': 'https://pegasofit.xnoxsoft.es/api/',
      'codigo_backend': 'PEGASOFIT',
    },
    {
      'codigo': 'OLYMPOGYM',
      'nombre': 'Olympo Gym',
      'ruta_global': 'https://olympogym.xnoxsoft.es/api/',
      'codigo_backend': 'OLYMPOGYM',
    },
    {
      'codigo': 'ENERGYLIFE',
      'nombre': 'Energy Life',
      'ruta_global': 'https://energylife.xnoxsoft.es/api/',
      'codigo_backend': 'ENERGYLIFE',
    },
    // Servidor de desarrollo: no viaja en la app publicada.
    if (kDebugMode)
      {
        'codigo': 'LOCAL',
        'nombre': 'Sistema Gimnasio VF',
        'ruta_global': 'http://192.168.1.113/sistema_gimnasio_vf/api/',
        'codigo_backend': 'LOCAL',
      },
  ];

  Database? _db;

  Future<Database> get db async {
    _db ??= await _abrir();
    return _db!;
  }

  Future<Database> _abrir() async {
    final ruta = p.join(await getDatabasesPath(), _nombreArchivo);
    return openDatabase(
      ruta,
      version: _version,
      onConfigure: (db) async {
        // Necesario para que ON DELETE CASCADE funcione.
        await db.execute('PRAGMA foreign_keys = ON');
      },
      onCreate: _crear,
      onUpgrade: _actualizar,
    );
  }

  /// Migraciones incrementales sin perder datos.
  Future<void> _actualizar(Database db, int desde, int hasta) async {
    if (desde < 2) {
      // v2: desglose de repeticiones por serie (p. ej. "12,10,8,8").
      await db.execute('ALTER TABLE marca ADD COLUMN reps_series TEXT');
    }
    if (desde < 3) {
      // v3: las series se normalizan en su propia tabla, agrupadas por sesión
      // (marca_id) e indexadas para lecturas rápidas.
      await _crearTablaSerie(db);
      // Migrar el texto "12,10,8,8" de cada marca a filas de la tabla serie.
      final marcas = await db.query('marca', columns: ['id', 'reps_series']);
      final batch = db.batch();
      for (final m in marcas) {
        final reps = _split(m['reps_series'] as String?);
        for (var i = 0; i < reps.length; i++) {
          batch.insert('serie', {
            'marca_id': m['id'],
            'numero': i + 1,
            'repeticiones': reps[i],
          });
        }
      }
      await batch.commit(noResult: true);
    }
    if (desde < 4) {
      // v4: empresa (multi-tenant). Guarda código, nombre y ruta base de la
      // API; la app apunta a la empresa marcada como activa.
      await _crearTablaEmpresa(db);
    }
    if (desde < 5) {
      // v5: el arranque ya no lista empresas, el usuario escribe el código de
      // su gimnasio. Se borra la empresa de desarrollo (quedaba activa y se
      // saltaba esa pantalla) y las del catálogo que nadie llegó a elegir.
      await db.delete(
        'empresa',
        where: 'codigo = ? OR activa = 0',
        whereArgs: [_codigoEmpresaDesarrollo],
      );
    }
    if (desde < 6) {
      // v6: los gimnasios conocidos viven en la tabla, con su URL exacta, para
      // consultarlos cuando se escribe el código.
      await _sembrarCodigosConocidos(db);
    }
    if (desde < 7) {
      // v7: el código que el servidor reconoce en sus peticiones (su constante
      // CODIGO_GIMNASIO) no es el que escribe el usuario, así que se guarda
      // aparte. Sin esto el registro de clientes tenía que volver a pedirlo.
      if (!await _existeColumna(db, 'empresa', 'codigo_backend')) {
        await db.execute('ALTER TABLE empresa ADD COLUMN codigo_backend TEXT');
      }
      await db.update('empresa', {
        'codigo_backend': _codigoBackendPorDefecto,
      }, where: 'codigo_backend IS NULL');
    }
    if (desde < 8) {
      // v8: el administrador puede armar una rutina para UN cliente. Sigue
      // siendo 'admin' (solo lectura), pero se marca para mostrarla aparte de
      // las generales de la sucursal.
      if (!await _existeColumna(db, 'rutina', 'personalizada')) {
        await db.execute(
          'ALTER TABLE rutina ADD COLUMN personalizada INTEGER NOT NULL DEFAULT 0',
        );
      }
    }
    if (desde < 9) {
      // v9: realinea `codigo_backend` con el valor sembrado. Un código que el
      // servidor no reconoce deja el registro de clientes sin sucursales, y
      // hasta ahora ese valor equivocado se quedaba guardado para siempre. Si
      // el gimnasio usa otro, el propio registro vuelve a resolverlo y lo pisa.
      for (final gimnasio in codigosConocidos) {
        await db.update(
          'empresa',
          {'codigo_backend': gimnasio['codigo_backend']},
          where:
              'codigo = ? AND (codigo_backend IS NULL OR codigo_backend != ?)',
          whereArgs: [gimnasio['codigo'], gimnasio['codigo_backend']],
        );
      }
    }
    if (desde < 10) {
      // v10: el ejercicio puede venir del catálogo del gimnasio, que trae
      // imágenes de referencia. Se guarda el id del catálogo y la URL de la
      // portada para verla sin conexión a la lista de sugerencias.
      if (!await _existeColumna(db, 'ejercicio', 'catalogo_id')) {
        await db.execute(
          'ALTER TABLE ejercicio ADD COLUMN catalogo_id INTEGER',
        );
      }
      if (!await _existeColumna(db, 'ejercicio', 'imagen_url')) {
        await db.execute('ALTER TABLE ejercicio ADD COLUMN imagen_url TEXT');
      }
    }
    if (desde < 11) {
      // v11: el ejercicio del catálogo puede traer un video de ejecución que el
      // gimnasio subió desde el web. Se guarda la URL (no el archivo): el video
      // se reproduce en streaming, así la base local no engorda.
      if (!await _existeColumna(db, 'ejercicio', 'video_url')) {
        await db.execute('ALTER TABLE ejercicio ADD COLUMN video_url TEXT');
      }
    }
    if (desde < 12) {
      // v12: marca del gimnasio. `paleta` es la plantilla de colores que eligió
      // (o `personalizada:RRGGBB`); `logo_url` y `nombre_comercial` son una
      // copia de sus ajustes del backend para pintarlos al abrir, sin red.
      for (final columna in ['paleta', 'logo_url', 'nombre_comercial']) {
        if (!await _existeColumna(db, 'empresa', columna)) {
          await db.execute('ALTER TABLE empresa ADD COLUMN $columna TEXT');
        }
      }
    }
    if (desde < 13) {
      // v13: descanso entre series que fija el gimnasio desde el web para cada
      // ejercicio de sus rutinas (el socio lo puede cambiar en su teléfono).
      if (!await _existeColumna(db, 'ejercicio', 'descanso_seg')) {
        await db.execute(
          'ALTER TABLE ejercicio ADD COLUMN descanso_seg INTEGER',
        );
      }
    }
    if (desde < 14) {
      // v14: medidas corporales del socio (pecho, bíceps, cintura…).
      await _crearTablaMedida(db);
    }
    if (desde < 15) {
      // v15: peso por serie, para subir o bajar la carga en una serie sin
      // tocar las demás. Las series existentes heredan el peso de su sesión.
      if (!await _existeColumna(db, 'serie', 'peso')) {
        await db.execute('ALTER TABLE serie ADD COLUMN peso REAL');
      }
      await db.execute(
        'UPDATE serie SET peso = (SELECT m.peso FROM marca m WHERE m.id = serie.marca_id) WHERE peso IS NULL',
      );
    }
    if (desde < 16) {
      // v16: ejercicios unilaterales (un brazo/pierna a la vez): la serie
      // guarda las repeticiones de cada lado.
      if (!await _existeColumna(db, 'ejercicio', 'unilateral')) {
        await db.execute(
          'ALTER TABLE ejercicio ADD COLUMN unilateral INTEGER NOT NULL DEFAULT 0',
        );
      }
      if (!await _existeColumna(db, 'serie', 'reps_izq')) {
        await db.execute('ALTER TABLE serie ADD COLUMN reps_izq INTEGER');
      }
      if (!await _existeColumna(db, 'serie', 'reps_der')) {
        await db.execute('ALTER TABLE serie ADD COLUMN reps_der INTEGER');
      }
    }
    if (desde < 17) {
      // v17: el entrenamiento se guarda en el backend (entrenamiento.php);
      // SQLite queda para cuando no hay internet. Las rutinas propias y todas
      // las sesiones ya existentes reciben su uid y quedan pendientes de subir.
      for (final tabla in ['rutina', 'marca']) {
        if (!await _existeColumna(db, tabla, 'uid')) {
          await db.execute('ALTER TABLE $tabla ADD COLUMN uid TEXT');
        }
        if (!await _existeColumna(db, tabla, 'pendiente')) {
          await db.execute(
            'ALTER TABLE $tabla ADD COLUMN pendiente INTEGER NOT NULL DEFAULT 0',
          );
        }
      }
      await db.execute(
        "UPDATE rutina SET uid = lower(hex(randomblob(16))), pendiente = 1 WHERE origen = 'cliente' AND uid IS NULL",
      );
      await db.execute(
        'UPDATE marca SET uid = lower(hex(randomblob(16))), pendiente = 1 WHERE uid IS NULL',
      );
      await _crearTablasSincronizacion(db);
    }
    if (desde < 18) {
      // v18: rutinas por metodología (circuito, HIIT, EMOM, AMRAP,
      // estaciones). Cada fila de rutina_dia es un bloque de un día con su
      // propia metodología, rondas y tiempos (un día puede tener varios); la
      // rutina guarda su tipo (o MIXTO); el ejercicio, su trabajo y peso.
      const columnas = {
        'rutina': {
          'tipo': "TEXT NOT NULL DEFAULT 'MUSCULACION'",
          'objetivo': 'TEXT',
          'nivel': 'TEXT',
          'duracion_seg': 'INTEGER',
        },
        'rutina_dia': {
          'tipo': "TEXT NOT NULL DEFAULT 'MUSCULACION'",
          'nombre': 'TEXT',
          'rondas': 'INTEGER NOT NULL DEFAULT 1',
          'descanso_ronda_seg': 'INTEGER',
          'tiempo_limite_seg': 'INTEGER',
          'intervalo_seg': 'INTEGER',
          'descanso_bloque_seg': 'INTEGER',
        },
        'ejercicio': {'trabajo_seg': 'INTEGER', 'peso_kg': 'REAL'},
      };
      for (final tabla in columnas.entries) {
        for (final c in tabla.value.entries) {
          if (!await _existeColumna(db, tabla.key, c.key)) {
            await db.execute(
              'ALTER TABLE ${tabla.key} ADD COLUMN ${c.key} ${c.value}',
            );
          }
        }
      }
    }
    if (desde < 19) {
      // v19: tempo de cada repetición (segundos al bajar y al subir) y
      // velocidad de ejecución (lento, rápido...) del ejercicio.
      const columnas = {
        'tempo_bajada_seg': 'INTEGER',
        'tempo_subida_seg': 'INTEGER',
        'velocidad': 'TEXT',
      };
      for (final c in columnas.entries) {
        if (!await _existeColumna(db, 'ejercicio', c.key)) {
          await db.execute(
            'ALTER TABLE ejercicio ADD COLUMN ${c.key} ${c.value}',
          );
        }
      }
    }
    if (desde < 20) {
      // v20: esfuerzo objetivo del ejercicio (RPE, escala de Borg).
      if (!await _existeColumna(db, 'ejercicio', 'rpe')) {
        await db.execute('ALTER TABLE ejercicio ADD COLUMN rpe INTEGER');
      }
    }
    if (desde < 21) {
      // v21: recuperación activa o pasiva entre los intervalos del HIIT.
      if (!await _existeColumna(db, 'rutina_dia', 'recuperacion')) {
        await db.execute('ALTER TABLE rutina_dia ADD COLUMN recuperacion TEXT');
      }
    }
    if (desde < 22) {
      // v22: el gimnasio indica si el ejercicio se hace con cada lado.
      if (!await _existeColumna(db, 'ejercicio', 'por_lado')) {
        await db.execute('ALTER TABLE ejercicio ADD COLUMN por_lado INTEGER NOT NULL DEFAULT 0');
      }
    }
  }

  /// Valor de partida para las filas que ya existían: mientras un gimnasio no
  /// esté configurado con su propio código, su servidor sigue reconociendo este.
  /// El arranque lo corrige en cuanto el servidor acepta el código real.
  static const String _codigoBackendPorDefecto = 'PASSIONFIT';

  /// Quita del teléfono todo lo del socio al eliminar su cuenta. La empresa se
  /// queda: es el gimnasio elegido, no un dato personal.
  Future<void> borrarDatosDelSocio() async {
    final base = await db;
    await base.transaction((txn) async {
      for (final tabla in const [
        'serie',
        'marca',
        'ejercicio',
        'rutina_dia',
        'rutina',
        'medida',
        'sync_borrado',
        'meta',
      ]) {
        await txn.delete(tabla);
      }
    });
  }

  Future<bool> _existeColumna(Database db, String tabla, String columna) async {
    final info = await db.rawQuery('PRAGMA table_info($tabla)');
    return info.any((c) => c['name'] == columna);
  }

  /// Inserta los gimnasios conocidos sin tocar los que ya estén (INSERT OR
  /// IGNORE por `codigo`), así no se pisa la empresa activa ni su URL.
  Future<void> _sembrarCodigosConocidos(Database db) async {
    final batch = db.batch();
    for (final gimnasio in codigosConocidos) {
      batch.insert('empresa', {
        'codigo': gimnasio['codigo'],
        'nombre': gimnasio['nombre'],
        'ruta_global': gimnasio['ruta_global'],
        'codigo_backend': gimnasio['codigo_backend'],
        'activa': 0,
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  Future<void> _crearTablaEmpresa(Database db) async {
    await db.execute('''
      CREATE TABLE empresa (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        codigo TEXT NOT NULL UNIQUE,
        nombre TEXT NOT NULL,
        ruta_global TEXT NOT NULL,
        codigo_backend TEXT,
        paleta TEXT,
        logo_url TEXT,
        nombre_comercial TEXT,
        activa INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  /// Medidas corporales por fecha. `zona` es la clave de ZonaMedida y
  /// `usuario_id` separa a los socios que compartan teléfono. Se suben a la BD
  /// central (`medidas.php`): `uid` evita duplicados al reintentar,
  /// `servidor_id` queda NULL hasta que el servidor la confirma y `eliminado`
  /// marca un borrado que aún no llegó al servidor.
  Future<void> _crearTablaMedida(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS medida (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        usuario_id TEXT NOT NULL,
        uid TEXT NOT NULL UNIQUE,
        servidor_id INTEGER,
        zona TEXT NOT NULL,
        fecha TEXT NOT NULL,
        valor REAL NOT NULL,
        eliminado INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_medida_usuario ON medida (usuario_id, zona)',
    );
  }

  /// Apoyo para subir el entrenamiento al backend. `uid` (rutina y marca) es
  /// el identificador compartido con el servidor y `pendiente` se incrementa
  /// en cada cambio local (0 = el servidor ya lo tiene). `sync_borrado` guarda
  /// los borrados que aún no llegaron al servidor y `meta` a qué usuario
  /// pertenece el entrenamiento guardado en el teléfono.
  Future<void> _crearTablasSincronizacion(Database db) async {
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_rutina_uid ON rutina (uid)',
    );
    await db.execute(
      'CREATE UNIQUE INDEX IF NOT EXISTS idx_marca_uid ON marca (uid)',
    );
    await db.execute('''
      CREATE TABLE IF NOT EXISTS sync_borrado (
        tipo TEXT NOT NULL,
        uid TEXT NOT NULL,
        PRIMARY KEY (tipo, uid)
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS meta (
        clave TEXT PRIMARY KEY,
        valor TEXT
      )
    ''');
  }

  Future<void> _crearTablaSerie(Database db) async {
    await db.execute('''
      CREATE TABLE serie (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        marca_id INTEGER NOT NULL,
        numero INTEGER NOT NULL,
        repeticiones INTEGER NOT NULL,
        peso REAL,
        reps_izq INTEGER,
        reps_der INTEGER,
        FOREIGN KEY (marca_id) REFERENCES marca (id) ON DELETE CASCADE
      )
    ''');
    await db.execute('CREATE INDEX idx_serie_marca ON serie (marca_id)');
  }

  /// "12,10,8,8" -> [12, 10, 8, 8] (ignora vacíos/no numéricos).
  List<int> _split(String? texto) {
    if (texto == null || texto.trim().isEmpty) return const [];
    return texto
        .split(',')
        .map((s) => int.tryParse(s.trim()) ?? 0)
        .where((n) => n > 0)
        .toList();
  }

  Future<void> _crear(Database db, int version) async {
    // origen: 'admin' = rutina sugerida (solo lectura, viene del backend)
    //         'cliente' = rutina propia del cliente (se sube al backend)
    // servidor_id: id de la rutina en el backend (solo rutinas 'admin').
    // personalizada: 1 si el administrador armó esa rutina 'admin' para este
    //                cliente en concreto (no la ven los demás).
    await db.execute('''
      CREATE TABLE rutina (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        servidor_id INTEGER,
        nombre TEXT NOT NULL,
        descripcion TEXT,
        origen TEXT NOT NULL,
        personalizada INTEGER NOT NULL DEFAULT 0,
        tipo TEXT NOT NULL DEFAULT 'MUSCULACION',
        objetivo TEXT,
        nivel TEXT,
        duracion_seg INTEGER,
        fecha_sync TEXT,
        uid TEXT,
        pendiente INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE TABLE rutina_dia (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        rutina_id INTEGER NOT NULL,
        dia_semana TEXT NOT NULL,
        orden INTEGER NOT NULL DEFAULT 0,
        tipo TEXT NOT NULL DEFAULT 'MUSCULACION',
        nombre TEXT,
        rondas INTEGER NOT NULL DEFAULT 1,
        descanso_ronda_seg INTEGER,
        tiempo_limite_seg INTEGER,
        intervalo_seg INTEGER,
        descanso_bloque_seg INTEGER,
        recuperacion TEXT,
        FOREIGN KEY (rutina_id) REFERENCES rutina (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE ejercicio (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        dia_id INTEGER NOT NULL,
        catalogo_id INTEGER,
        imagen_url TEXT,
        video_url TEXT,
        descanso_seg INTEGER,
        trabajo_seg INTEGER,
        peso_kg REAL,
        tempo_bajada_seg INTEGER,
        tempo_subida_seg INTEGER,
        velocidad TEXT,
        rpe INTEGER,
        por_lado INTEGER NOT NULL DEFAULT 0,
        nombre TEXT NOT NULL,
        series INTEGER NOT NULL DEFAULT 0,
        repeticiones INTEGER NOT NULL DEFAULT 0,
        observaciones TEXT,
        unilateral INTEGER NOT NULL DEFAULT 0,
        orden INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (dia_id) REFERENCES rutina_dia (id) ON DELETE CASCADE
      )
    ''');

    // Las marcas son el historial de progreso (peso/reps por fecha). Alimentan
    // los reportes de avance y deben sobrevivir a las sincronizaciones.
    await db.execute('''
      CREATE TABLE marca (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        ejercicio_id INTEGER NOT NULL,
        fecha TEXT NOT NULL,
        peso REAL NOT NULL,
        repeticiones INTEGER NOT NULL,
        reps_series TEXT,
        uid TEXT,
        pendiente INTEGER NOT NULL DEFAULT 0,
        FOREIGN KEY (ejercicio_id) REFERENCES ejercicio (id) ON DELETE CASCADE
      )
    ''');

    // Series de cada marca/sesión, normalizadas y agrupadas por marca_id.
    await _crearTablaSerie(db);

    // Empresa (multi-tenant): trae los gimnasios conocidos y se completa con el
    // código que el usuario escribe en el primer arranque.
    await _crearTablaEmpresa(db);
    await _sembrarCodigosConocidos(db);

    await _crearTablaMedida(db);
    await _crearTablasSincronizacion(db);

    await db.execute(
      'CREATE INDEX idx_rutina_dia_rutina ON rutina_dia (rutina_id)',
    );
    await db.execute('CREATE INDEX idx_ejercicio_dia ON ejercicio (dia_id)');
    await db.execute(
      'CREATE INDEX idx_marca_ejercicio ON marca (ejercicio_id)',
    );
  }
}
