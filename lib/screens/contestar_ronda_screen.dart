import 'package:flutter/material.dart';
import 'package:page_flip/page_flip.dart';
import '../models/curioso.dart';
import '../services/pocketbase_service.dart';
import '../services/local_storage_service.dart';
import 'home_screen.dart';
import 'crear_curioso_screen.dart';

class ContestarRondaScreen extends StatefulWidget {
  final String curiosoId;
  final bool forzarPestanaEscribir;

  const ContestarRondaScreen({
    super.key, 
    required this.curiosoId,
    this.forzarPestanaEscribir = false,
  });
  
  @override
  State<ContestarRondaScreen> createState() => _ContestarRondaScreenState();
}

class _ContestarRondaScreenState extends State<ContestarRondaScreen> {
  Curioso? _curioso;
  bool _cargando = true;
  bool _enviando = false;
  bool _modoReingreso = false;
  String _miUuid = '';
  
  // Switch Global para toda la app (en esta pantalla)
  bool _letraManuscrita = true; 

  final _nombreController = TextEditingController();
  final _emailController = TextEditingController();
  final _preguntaExtraController = TextEditingController();
  final _respuestaMiPreguntaController = TextEditingController();
  final Map<String, TextEditingController> _respuestasControllers = {};
  final Map<String, TextEditingController> _respuestasExtrasControllers = {};

  final List<Color> _coloresParticipantes = [
    Colors.deepPurple,
    Colors.pink,
    Colors.green,
    Colors.orange,
    Colors.teal,
  ];

  @override
  void initState() {
    super.initState();
    _cargarCurioso();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _preguntaExtraController.dispose();
    _respuestaMiPreguntaController.dispose();
    for (final c in _respuestasControllers.values) {
      c.dispose();
    }
    for (final c in _respuestasExtrasControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargarCurioso() async {
    _miUuid = await LocalStorageService.obtenerUuid();
    final curioso = await PocketBaseService.obtenerCurioso(widget.curiosoId);
    if (!mounted) return;

    if (curioso == null) {
      setState(() {
        _curioso = null;
        _cargando = false;
      });
      return;
    }

    final miParticipante = curioso.participantePorDispositivo(_miUuid);
    final modoReingreso = miParticipante != null;

    if (modoReingreso) {
      _nombreController.text = miParticipante.nombre;
      _emailController.text = miParticipante.email;
      _preguntaExtraController.text = miParticipante.preguntaExtra;
      _respuestaMiPreguntaController.text = miParticipante.respuestaSuPregunta;

      final pendientes = curioso.preguntasExtraPendientes(miParticipante);
      for (final pregunta in pendientes) {
        _respuestasExtrasControllers[pregunta] = TextEditingController();
      }
    } else {
      for (final pregunta in curioso.preguntas) {
        _respuestasControllers[pregunta] = TextEditingController();
      }
      for (final p in curioso.participantes) {
        if (p.preguntaExtra.isNotEmpty) {
          _respuestasExtrasControllers[p.preguntaExtra] = TextEditingController();
        }
      }
    }

    setState(() {
      _curioso = curioso;
      _cargando = false;
      _modoReingreso = modoReingreso;
    });
  }

  Future<void> _enviar() async {
    if (_curioso == null) return;

    if (!_modoReingreso) {
      if (_nombreController.text.trim().isEmpty) {
        _mensaje('Ingresa tu nombre');
        return;
      }
      for (final entry in _respuestasControllers.entries) {
        if (entry.value.text.trim().isEmpty) {
          _mensaje('Contesta todas las preguntas');
          return;
        }
      }
      for (final entry in _respuestasExtrasControllers.entries) {
        if (entry.value.text.trim().isEmpty) {
          _mensaje('Contesta las preguntas extra de otros');
          return;
        }
      }
      final preguntaExtra = _preguntaExtraController.text.trim();
      final respuestaMiPregunta = _respuestaMiPreguntaController.text.trim();
      if (preguntaExtra.isNotEmpty && respuestaMiPregunta.isEmpty) {
        _mensaje('Responde tu propia pregunta extra');
        return;
      }
    } else {
      for (final entry in _respuestasExtrasControllers.entries) {
        if (entry.value.text.trim().isEmpty) {
          _mensaje('Contesta las preguntas extra pendientes');
          return;
        }
      }
    }

    setState(() => _enviando = true);

    if (_modoReingreso) {
      final participantesActualizados = List<Participante>.from(_curioso!.participantes);
      final index = participantesActualizados.indexWhere((p) => p.dispositivoId == _miUuid);
      if (index == -1) {
        setState(() => _enviando = false);
        _mensaje('Error: no se encontró tu hoja');
        return;
      }
      final actual = participantesActualizados[index];
      final nuevasRespuestas = Map<String, String>.from(actual.respuestasAExtras);
      for (final entry in _respuestasExtrasControllers.entries) {
        nuevasRespuestas[entry.key] = entry.value.text.trim();
      }
      participantesActualizados[index] = Participante(
        nombre: actual.nombre,
        email: actual.email,
        dispositivoId: actual.dispositivoId,
        esDueno: actual.esDueno,
        orden: actual.orden,
        respuestas10Fijas: actual.respuestas10Fijas,
        preguntaExtra: actual.preguntaExtra,
        respuestaSuPregunta: actual.respuestaSuPregunta,
        respuestasAExtras: nuevasRespuestas,
        fechaContestado: DateTime.now(),
      );
      _curioso!.participantes = participantesActualizados;
    } else {
      final respuestas10Fijas = <String, String>{};
      int indice = 0;
      for (final entry in _respuestasControllers.entries) {
        respuestas10Fijas[indice.toString()] = entry.value.text.trim();
        indice++;
      }
      final respuestasAExtras = <String, String>{};
      for (final entry in _respuestasExtrasControllers.entries) {
        respuestasAExtras[entry.key] = entry.value.text.trim();
      }
      final nuevoParticipante = Participante(
        nombre: _nombreController.text.trim(),
        email: _emailController.text.trim(),
        dispositivoId: _miUuid,
        esDueno: false,
        orden: _curioso!.participantes.length + 1,
        respuestas10Fijas: respuestas10Fijas,
        preguntaExtra: _preguntaExtraController.text.trim(),
        respuestaSuPregunta: _respuestaMiPreguntaController.text.trim(),
        respuestasAExtras: respuestasAExtras,
        fechaContestado: DateTime.now(),
      );
      final participantesActualizados = List<Participante>.from(_curioso!.participantes);
      participantesActualizados.add(nuevoParticipante);
      _curioso!.participantes = participantesActualizados;
    }

    if (_curioso!.receptores.length >= _curioso!.maxReceptores) {
      _curioso!.estadoGeneral = 'completado';
    }

    final exito = await PocketBaseService.actualizarCurioso(_curioso!);

    if (!mounted) return;
    if (exito) {
      await LocalStorageService.marcarComoContestado(widget.curiosoId);
      if (mounted) {
        _mensaje('¡Respuestas enviadas!');
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } else {
      setState(() => _enviando = false);
      _mensaje('Error al enviar');
    }
  }

  void _mensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_curioso == null) {
      return const Scaffold(body: Center(child: Text('Curioso no encontrado')));
    }

    final List<Widget> paginas = [
      _buildPortada(),
      _buildInstrucciones(),
      ..._curioso!.participantes.asMap().entries.map((entry) {
        final i = entry.key;
        final p = entry.value;
        final color = _coloresParticipantes[i % _coloresParticipantes.length];
        final esMia = p.dispositivoId == _miUuid;
        if (esMia && _modoReingreso) {
          return _buildMiHojaReingreso(p, color);
        }
        return _buildTabParticipanteLectura(p, color);
      }),
      if (!_modoReingreso) _buildFormularioCompleto(),
    ];

    return Scaffold(
      backgroundColor: Colors.grey,
      appBar: AppBar(
        backgroundColor: Colors.deepPurple,
        leading: IconButton(
          icon: const Icon(Icons.home, color: Colors.white),
          onPressed: () {
            Navigator.pushAndRemoveUntil(
              context,
              MaterialPageRoute(builder: (context) => const HomeScreen()),
              (Route<dynamic> route) => false,
            );
          },
        ),
        title: const Text('Cuaderno Curioso', style: TextStyle(color: Colors.white)),
        actions: [
          // SWITCH EN LA APPBAR (GLOBAL)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                const Icon(Icons.edit, color: Colors.white, size: 16),
                Switch(
                  value: _letraManuscrita,
                  activeColor: Colors.amber,
                  onChanged: (value) {
                    setState(() {
                      _letraManuscrita = value;
                    });
                  },
                ),
                const Icon(Icons.text_fields, color: Colors.white, size: 16),
              ],
            ),
          ),
        ],
      ),
      body: Center(
        child: Container(
          margin: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 20,
                spreadRadius: 5,
              ),
            ],
          ),
          child: PageFlipWidget(
            key: GlobalKey<PageFlipWidgetState>(),
            backgroundColor: Colors.grey[300]!,
            lastPage: _buildFinCuaderno(),
            children: paginas,
          ),
        ),
      ),
    );
  }

  Widget _buildFinCuaderno() {
    return Container(
      color: const Color(0xFFFFF8DC),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(30.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.menu_book, size: 80, color: Colors.deepPurple),
              const SizedBox(height: 20),
              const Text(
                'Fin del cuaderno',
                style: TextStyle(fontFamily: 'cursive', fontSize: 28, fontWeight: FontWeight.bold, color: Colors.deepPurple),
              ),
              const SizedBox(height: 40),
              const Text(
                '¿Te gustó la experiencia?',
                style: TextStyle(fontSize: 18, color: Colors.black54),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const CrearCuriosoScreen()),
                    );
                  },
                  icon: const Icon(Icons.add, color: Colors.white),
                  label: const Text('Crear mi propio Curioso', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.deepPurple,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortada() {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/portada_azul.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(40.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 100),
              Text(
                _curioso!.nombre,
                style: TextStyle(
                  fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
                  fontSize: 40,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              Text(
                'Creado por: ${_curioso!.participantes.firstWhere((p) => p.esDueno).nombre}',
                style: TextStyle(
                  fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
                  fontSize: 20,
                  color: Colors.black54,
                ),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstrucciones() {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/hoja_cuadriculada.png'),
          fit: BoxFit.cover,
        ),
      ),
      padding: const EdgeInsets.only(left: 50, top: 40, right: 30, bottom: 30),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.info_outline, size: 60, color: Colors.blueGrey),
          const SizedBox(height: 20),
          Text(
            'Instrucciones',
            style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 30, fontWeight: FontWeight.bold, color: Colors.black87),
          ),
          const SizedBox(height: 20),
          Text(
            '1. Busca la hoja que dice "Tu hoja" al final del cuaderno.\n\n'
            '2. Contesta las 10 preguntas y envía.\n\n'
            '3. Si ya contestaste, busca tu nombre para ver tus respuestas y contesta las preguntas extra.',
            style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 18, height: 1.5, color: Colors.black87),
          ),
        ],
      ),
    );
  }

  Widget _buildMiHojaReingreso(Participante p, Color color) {
    final pendientes = _curioso!.preguntasExtraPendientes(p);

    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/hoja_cuadriculada.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.only(left: 50, top: 40, right: 30, bottom: 30),
        children: [
          Text(
            'Tu hoja',
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontSize: 32, 
              fontWeight: FontWeight.bold, 
              color: color
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Nombre: ${p.nombre}',
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontSize: 20, 
              color: Colors.black87
            ),
          ),
          const Divider(color: Colors.black54, thickness: 1),
          const SizedBox(height: 20),
          ..._curioso!.preguntas.asMap().entries.map((entry) {
            final respuesta = p.respuestas10Fijas[entry.key.toString()];
            final textoRespuesta = (respuesta == null || respuesta.isEmpty) ? '—' : respuesta;
            return _buildPreguntaConRespuesta(
              numero: entry.key + 1,
              pregunta: entry.value,
              respuesta: textoRespuesta,
            );
          }),
          if (p.preguntaExtra.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Mi pregunta extra:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
            const SizedBox(height: 10),
            _buildPreguntaExtra(
              pregunta: p.preguntaExtra,
              autor: p.nombre,
              respuesta: p.respuestaSuPregunta,
            ),
          ],
          if (pendientes.isNotEmpty) ...[
            const SizedBox(height: 25),
            Text('Preguntas extra pendientes:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
            const SizedBox(height: 10),
            ...pendientes.map((pregunta) {
              final autor = _buscarAutorPregunta(pregunta);
              final respuestaOriginal = _buscarRespuestaOriginal(pregunta);
              final controller = _respuestasExtrasControllers[pregunta];
              if (controller == null) return const SizedBox();

              return _buildPreguntaExtraField(
                pregunta: pregunta,
                autor: autor,
                respuestaOriginal: respuestaOriginal,
                controller: controller,
              );
            }),
            const SizedBox(height: 25),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _enviando ? null : _enviar,
                icon: _enviando
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send, color: Colors.white),
                label: Text(
                  _enviando ? 'Enviando...' : 'Enviar Respuestas',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.green,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 25),
            Container(
              padding: const EdgeInsets.all(15),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.green, width: 2),
              ),
              child: const Row(
                children: [
                  Icon(Icons.check_circle, color: Colors.green, size: 24),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '¡No tienes preguntas pendientes!',
                      style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFormularioCompleto() {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/hoja_cuadriculada.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.only(left: 50, top: 40, right: 30, bottom: 30),
        children: [
          Text(
            'Tu hoja',
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontSize: 32, 
              fontWeight: FontWeight.bold, 
              color: Colors.deepPurple
            ),
          ),
          const SizedBox(height: 10),
          Text('Llena tu hoja del cuaderno.', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 18, color: Colors.black54)),
          const Divider(color: Colors.black54, thickness: 1),
          const SizedBox(height: 20),
          Text('Tu nombre:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _nombreController,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 16),
            decoration: InputDecoration(
              hintText: 'Ej: María',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              prefixIcon: const Icon(Icons.person),
            ),
          ),
          const SizedBox(height: 15),
          Text('Tu email (opcional):', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 16),
            decoration: InputDecoration(
              hintText: 'tu@email.com',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              prefixIcon: const Icon(Icons.email),
            ),
          ),
          const SizedBox(height: 25),
          Text('Responde las 10 preguntas:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          ..._curioso!.preguntas.asMap().entries.map((entry) {
            final controller = _respuestasControllers[entry.value]!;
            return _buildPreguntaField(
              numero: entry.key + 1,
              pregunta: entry.value,
              controller: controller,
            );
          }),
          if (_respuestasExtrasControllers.isNotEmpty) ...[
            const SizedBox(height: 25),
            Text('❓ Preguntas extra de otros:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
            const SizedBox(height: 10),
            ..._respuestasExtrasControllers.entries.map((entry) {
              final autor = _buscarAutorPregunta(entry.key);
              final respuestaOriginal = _buscarRespuestaOriginal(entry.key);
              return _buildPreguntaExtraField(
                pregunta: entry.key,
                autor: autor,
                respuestaOriginal: respuestaOriginal,
                controller: entry.value,
              );
            }),
          ],
          const SizedBox(height: 25),
          Text('¿Quieres agregar una pregunta extra?', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
          const SizedBox(height: 5),
          const Text('(Será contestada por los demás)', style: TextStyle(fontSize: 14, color: Colors.black54)),
          const SizedBox(height: 10),
          TextField(
            controller: _preguntaExtraController,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 16),
            maxLines: null,
            minLines: 2,
            decoration: InputDecoration(
              hintText: 'Escribe tu pregunta aquí...',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              prefixIcon: const Icon(Icons.help_outline, color: Colors.black),
            ),
          ),
          const SizedBox(height: 15),
          Text('Tu respuesta a tu propia pregunta:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black)),
          const SizedBox(height: 5),
          const Text('(Obligatorio si escribiste una pregunta)', style: TextStyle(fontSize: 12, color: Colors.black54)),
          const SizedBox(height: 10),
          TextField(
            controller: _respuestaMiPreguntaController,
            keyboardType: TextInputType.multiline,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 16),
            maxLines: null,
            minLines: 2,
            decoration: InputDecoration(
              hintText: 'Tu respuesta...',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              prefixIcon: const Icon(Icons.edit_note, color: Colors.black),
            ),
          ),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _enviando ? null : _enviar,
              icon: _enviando
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.send, color: Colors.white),
              label: Text(
                _enviando ? 'Enviando...' : 'Enviar Respuestas',
                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.green,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabParticipanteLectura(Participante p, Color color) {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/hoja_cuadriculada.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.only(left: 50, top: 40, right: 30, bottom: 30),
        children: [
          Text(
            p.esDueno ? 'Hoja del Dueño' : 'Hoja de ${p.nombre}',
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontSize: 28, 
              fontWeight: FontWeight.bold, 
              color: color
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Nombre: ${p.nombre}',
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontSize: 20, 
              color: Colors.black87
            ),
          ),
          const Divider(color: Colors.black54, thickness: 1),
          const SizedBox(height: 20),
          ..._curioso!.preguntas.asMap().entries.map((entry) {
            final respuesta = p.respuestas10Fijas[entry.key.toString()];
            final textoRespuesta = (respuesta == null || respuesta.isEmpty) ? '—' : respuesta;
            return _buildPreguntaConRespuesta(
              numero: entry.key + 1,
              pregunta: entry.value,
              respuesta: textoRespuesta,
            );
          }),
          if (p.preguntaExtra.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Su pregunta extra:', style: TextStyle(fontFamily: _letraManuscrita ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black)),
            const SizedBox(height: 10),
            _buildPreguntaExtra(
              pregunta: p.preguntaExtra,
              autor: p.nombre,
              respuesta: p.respuestaSuPregunta,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPreguntaConRespuesta({
    required int numero,
    required String pregunta,
    required String respuesta,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$numero. $pregunta', 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontWeight: FontWeight.bold, 
              fontSize: 14, 
              color: Colors.black
            )
          ),
          const SizedBox(height: 5),
          Text(
            respuesta, 
            style: const TextStyle(
              fontFamily: 'Roboto', 
              fontSize: 10, 
              color: Colors.black
            )
          ),
        ],
      ),
    );
  }

  Widget _buildPreguntaExtra({
    required String pregunta,
    required String autor,
    required String respuesta,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.purple.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pregunta, 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontWeight: FontWeight.bold, 
              fontSize: 14, 
              color: Colors.black
            )
          ),
          const SizedBox(height: 3),
          Text(
            'Pregunta de: $autor', 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontStyle: FontStyle.italic, 
              fontSize: 12, 
              color: Colors.black87
            )
          ),
          const SizedBox(height: 8),
          Text(
            respuesta, 
            style: const TextStyle(
              fontFamily: 'Roboto', 
              fontSize: 10, 
              color: Colors.black87
            )
          ),
        ],
      ),
    );
  }

  Widget _buildPreguntaField({
    required int numero,
    required String pregunta,
    required TextEditingController controller,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$numero. $pregunta', 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontWeight: FontWeight.bold, 
              fontSize: 14, 
              color: Colors.black
            )
          ),
          const SizedBox(height: 5),
          TextField(
            controller: controller,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 10, color: Colors.black),
            decoration: InputDecoration(
              hintText: 'Escribe tu respuesta...',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              isDense: true,
            ),
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  Widget _buildPreguntaExtraField({
    required String pregunta,
    required String autor,
    required String respuestaOriginal,
    required TextEditingController controller,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.purple.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            pregunta, 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontWeight: FontWeight.bold, 
              fontSize: 14, 
              color: Colors.black
            )
          ),
          const SizedBox(height: 3),
          Text(
            'Pregunta de: $autor', 
            style: TextStyle(
              fontFamily: _letraManuscrita ? 'cursive' : 'Roboto',
              fontStyle: FontStyle.italic, 
              fontSize: 12, 
              color: Colors.black87
            )
          ),
          if (respuestaOriginal.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text('💬 $autor: "$respuestaOriginal"', style: const TextStyle(fontFamily: 'Roboto', fontSize: 10, color: Colors.black87)),
          ],
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            style: const TextStyle(fontFamily: 'Roboto', fontSize: 10, color: Colors.black),
            decoration: InputDecoration(
              hintText: 'Tu respuesta...',
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.8),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              isDense: true,
            ),
            maxLines: 2,
          ),
        ],
      ),
    );
  }

  String _buscarAutorPregunta(String pregunta) {
    if (_curioso == null) return 'Desconocido';
    for (final p in _curioso!.participantes) {
      if (p.preguntaExtra == pregunta) return p.nombre;
    }
    return 'Desconocido';
  }

  String _buscarRespuestaOriginal(String pregunta) {
    if (_curioso == null) return '';
    for (final p in _curioso!.participantes) {
      if (p.preguntaExtra == pregunta) return p.respuestaSuPregunta;
    }
    return '';
  }
}