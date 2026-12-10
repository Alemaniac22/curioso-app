class Curioso {
  String? id;
  String nombre;
  String creadorId;
  String creadorEmail;
  List<String> preguntas;
  List<Participante> participantes;
  int maxReceptores;
  String estadoGeneral;
  DateTime fechaCreacion;
  DateTime fechaExpiracion;
  bool leidoPorDueno;
  List<String> compartidoCon;

  Curioso({
    this.id,
    required this.nombre,
    required this.creadorId,
    required this.creadorEmail,
    required this.preguntas,
    required this.participantes,
    required this.maxReceptores,
    this.estadoGeneral = 'en_progreso',
    DateTime? fechaCreacion,
    DateTime? fechaExpiracion,
    this.leidoPorDueno = false,
    List<String>? compartidoCon,
  })  : fechaCreacion = fechaCreacion ?? DateTime.now(),
        fechaExpiracion = fechaExpiracion ?? DateTime.now().add(const Duration(days: 1)),
        compartidoCon = compartidoCon ?? [];

  bool get estaCompleto => estadoGeneral == 'completado';
  bool get estaExpirado => DateTime.now().isAfter(fechaExpiracion);

  List<Participante> get receptores =>
      participantes.where((p) => !p.esDueno).toList();

  Participante? participantePorDispositivo(String dispositivoId) {
    try {
      return participantes.firstWhere((p) => p.dispositivoId == dispositivoId);
    } catch (_) {
      return null;
    }
  }

  List<String> preguntasExtraPendientes(Participante participante) {
    final pendientes = <String>[];
    for (final p in participantes) {
      if (p.preguntaExtra.isNotEmpty && 
          p.dispositivoId != participante.dispositivoId && 
          !participante.respuestasAExtras.containsKey(p.preguntaExtra)) {
        pendientes.add(p.preguntaExtra);
      }
    }
    return pendientes;
  }

  // --- MAPEO PARA POCKETBASE (SNAKE_CASE) ---
  Map<String, dynamic> toJson() {
    return {
      'nombre': nombre,
      'creador_id': creadorId,
      'creador_email': creadorEmail,
      'preguntas': preguntas,
      'participantes': participantes.map((p) => p.toJson()).toList(),
      'max_receptores': maxReceptores,
      'estado_general': estadoGeneral,
      'fecha_creacion': fechaCreacion.toIso8601String(),
      'fecha_expiracion': fechaExpiracion.toIso8601String(),
      'leido_por_dueno': leidoPorDueno,
      'compartido_con': compartidoCon,
    };
  }

  factory Curioso.fromJson(Map<String, dynamic> json, String id) {
    return Curioso(
      id: id,
      nombre: json['nombre'] ?? '',
      creadorId: json['creador_id'] ?? '',
      creadorEmail: json['creador_email'] ?? '',
      preguntas: List<String>.from(json['preguntas'] ?? []),
      participantes: (json['participantes'] as List? ?? [])
          .map((p) => Participante.fromJson(p))
          .toList(),
      maxReceptores: json['max_receptores'] ?? 3,
      estadoGeneral: json['estado_general'] ?? 'en_progreso',
      fechaCreacion: json['fecha_creacion'] != null 
          ? DateTime.parse(json['fecha_creacion']) 
          : DateTime.now(),
      fechaExpiracion: json['fecha_expiracion'] != null 
          ? DateTime.parse(json['fecha_expiracion']) 
          : DateTime.now().add(const Duration(days: 1)),
      leidoPorDueno: json['leido_por_dueno'] ?? false,
      compartidoCon: List<String>.from(json['compartido_con'] ?? []),
    );
  }
}

class Participante {
  String nombre;
  String email;
  String dispositivoId;
  bool esDueno;
  int orden;
  Map<String, String> respuestas10Fijas;
  String preguntaExtra;
  String respuestaSuPregunta;
  Map<String, String> respuestasAExtras;
  DateTime fechaContestado;

  Participante({
    required this.nombre,
    required this.email,
    required this.dispositivoId,
    required this.esDueno,
    required this.orden,
    required this.respuestas10Fijas,
    required this.preguntaExtra,
    required this.respuestaSuPregunta,
    required this.respuestasAExtras,
    required this.fechaContestado,
  });

  // --- MAPEO PARA POCKETBASE (SNAKE_CASE) ---
  Map<String, dynamic> toJson() {
    return {
      'nombre': nombre,
      'email': email,
      'dispositivo_id': dispositivoId,
      'es_dueno': esDueno,
      'orden': orden,
      'respuestas10_fijas': respuestas10Fijas,
      'pregunta_extra': preguntaExtra,
      'respuesta_su_pregunta': respuestaSuPregunta,
      'respuestas_a_extras': respuestasAExtras,
      'fecha_contestado': fechaContestado.toIso8601String(),
    };
  }

  factory Participante.fromJson(Map<String, dynamic> json) {
    return Participante(
      nombre: json['nombre'] ?? '',
      email: json['email'] ?? '',
      dispositivoId: json['dispositivo_id'] ?? '',
      esDueno: json['es_dueno'] ?? false,
      orden: json['orden'] ?? 1,
      respuestas10Fijas: Map<String, String>.from(json['respuestas10_fijas'] ?? {}),
      preguntaExtra: json['pregunta_extra'] ?? '',
      respuestaSuPregunta: json['respuesta_su_pregunta'] ?? '',
      respuestasAExtras: Map<String, String>.from(json['respuestas_a_extras'] ?? {}),
      fechaContestado: json['fecha_contestado'] != null 
          ? DateTime.parse(json['fecha_contestado']) 
          : DateTime.now(),
    );
  }
}