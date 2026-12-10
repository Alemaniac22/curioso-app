import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:page_flip/page_flip.dart';
import 'package:share_plus/share_plus.dart';
import '../models/curioso.dart';
import '../services/pocketbase_service.dart';
import '../services/local_storage_service.dart';
import 'mis_curiosos_screen.dart';
import 'home_screen.dart';

const int maxReceptoresFree = 6;
const int maxEdiciones = 3;

class CrearCuriosoScreen extends StatefulWidget {
  const CrearCuriosoScreen({super.key});

  @override
  State<CrearCuriosoScreen> createState() => _CrearCuriosoScreenState();
}

class _CrearCuriosoScreenState extends State<CrearCuriosoScreen> {
  final TextEditingController _nombreCuriosoController = TextEditingController();
  final TextEditingController _nombreController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _maxReceptoresController = TextEditingController(text: '3');
  final List<TextEditingController> _preguntasControllers = List.generate(10, (_) => TextEditingController());
  final List<TextEditingController> _respuestasControllers = List.generate(10, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(10, (_) => FocusNode());

  final Set<int> _preguntasModificadas = {};
  bool _cargando = false;
  
  final ValueNotifier<bool> _letraManuscrita = ValueNotifier<bool>(true);

  // ESTA LLAVE GLOBAL ES LA CLAVE PARA QUE EL CUADERNO NO SE REINICIE
  final GlobalKey<PageFlipWidgetState> _pageFlipKey = GlobalKey<PageFlipWidgetState>();

  final List<String> _preguntasSugeridas = [
    '¿Dónde vives?',
    '¿Cuál es tu teléfono?',
    '¿Tienes mascota?',
    '¿Cuál es tu comida favorita?',
    '¿Qué música te gusta?',
    '¿Cuál es tu color favorito?',
    '¿Qué haces en tu tiempo libre?',
    '¿Cuál es tu película favorita?',
    '¿A dónde te gustaría viajar?',
    '¿Cuál es tu mayor sueño?',
  ];

  @override
  void initState() {
    super.initState();
    for (int i = 0; i < 10; i++) {
      _preguntasControllers[i].text = _preguntasSugeridas[i];
      _focusNodes[i].addListener(() {
        if (!_focusNodes[i].hasFocus) {
          _verificarEdicion(i);
        }
      });
    }
  }

  void _verificarEdicion(int index) {
    final textoActual = _preguntasControllers[index].text.trim();
    final textoSugerido = _preguntasSugeridas[index];
    
    if (textoActual != textoSugerido) {
      if (!_preguntasModificadas.contains(index)) {
        if (_preguntasModificadas.length >= maxEdiciones) {
          _preguntasControllers[index].text = textoSugerido;
          _mostrarMensajePremium('Solo puedes editar $maxEdiciones preguntas en la versión gratis. Obtén Curioso Premium para editar ilimitadas.');
          return;
        }
        
        setState(() {
          _preguntasModificadas.add(index);
        });
      }
    } else {
      if (_preguntasModificadas.contains(index)) {
        setState(() {
          _preguntasModificadas.remove(index);
        });
      }
    }
  }

  @override
  void dispose() {
    _nombreCuriosoController.dispose();
    _nombreController.dispose();
    _emailController.dispose();
    _maxReceptoresController.dispose();
    for (var controller in _preguntasControllers) {
      controller.dispose();
    }
    for (var controller in _respuestasControllers) {
      controller.dispose();
    }
    for (var node in _focusNodes) {
      node.dispose();
    }
    _letraManuscrita.dispose();
    super.dispose();
  }

  Future<void> _crearYCompartir() async {
    if (_nombreCuriosoController.text.isEmpty) {
      _mostrarMensaje('Ingresa el nombre del curioso');
      return;
    }
    if (_nombreController.text.isEmpty) {
      _mostrarMensaje('Completa tu nombre');
      return;
    }

    for (int i = 0; i < 10; i++) {
      if (_respuestasControllers[i].text.trim().isEmpty) {
        _mostrarMensaje('Contesta todas las preguntas (${i + 1})');
        return;
      }
    }

    final maxReceptores = int.tryParse(_maxReceptoresController.text.trim());
    if (maxReceptores == null || maxReceptores < 1) {
      _mostrarMensaje('Ingresa un número válido de personas');
      return;
    }

    if (maxReceptores > maxReceptoresFree) {
      if (mounted) {
        _mostrarMensajePremium('La versión gratis permite máximo $maxReceptoresFree personas. Obtén Curioso Premium para compartir con más.');
      }
      return;
    }

    final puede = await LocalStorageService.puedeCrearCurioso();
    if (!puede) {
      if (mounted) {
        _mostrarMensajePremium('Has alcanzado el límite de 3 curiosos gratis. Obtén Curioso Premium para crear ilimitados.');
      }
      return;
    }

    final preguntas = _preguntasControllers
        .map((c) => c.text.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    if (preguntas.length < 10) {
      _mostrarMensaje('Completa las 10 preguntas');
      return;
    }

    setState(() => _cargando = true);

    final uuid = await LocalStorageService.obtenerUuid();
    await LocalStorageService.guardarNombre(_nombreController.text);
    if (_emailController.text.isNotEmpty) {
      await LocalStorageService.guardarEmail(_emailController.text);
    }

    final respuestas10Fijas = <String, String>{};
    for (int i = 0; i < 10; i++) {
      respuestas10Fijas[i.toString()] = _respuestasControllers[i].text.trim();
    }

    final participanteDueno = Participante(
      nombre: _nombreController.text,
      email: _emailController.text,
      dispositivoId: uuid,
      esDueno: true,
      orden: 1,
      respuestas10Fijas: respuestas10Fijas,
      preguntaExtra: '',
      respuestaSuPregunta: '',
      respuestasAExtras: {},
      fechaContestado: DateTime.now(),
    );

    final curioso = Curioso(
      nombre: _nombreCuriosoController.text,
      creadorId: uuid,
      creadorEmail: _emailController.text,
      preguntas: preguntas,
      participantes: [participanteDueno],
      maxReceptores: maxReceptores,
      estadoGeneral: 'en_progreso',
    );

    final resultado = await PocketBaseService.crearCurioso(curioso);

    setState(() => _cargando = false);

    if (resultado != null && resultado.id != null) {
      await LocalStorageService.agregarCuriosoLocal(resultado.id!);
      await LocalStorageService.incrementarContador();
      if (mounted) _mostrarDialogoCompartir(resultado);
    } else {
      if (mounted) _mostrarMensaje('Error al crear el curioso');
    }
  }

  void _mostrarMensajePremium(String mensaje) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('✨ Obtén Curioso Premium', style: TextStyle(color: Colors.deepPurple)),
        content: Text(mensaje),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Ahora no', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('La compra estará disponible próximamente.')),
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple),
            child: const Text('Ver Premium'),
          ),
        ],
      ),
    );
  }

  void _mostrarDialogoCompartir(Curioso curioso) {
    final link = 'https://contestar.alemaniac.online/curioso/${curioso.id}';
    final mensaje = '¡Contesta mi curioso! 🎯\n\nAbre este enlace:\n$link';

    void irAMisCuriosos() {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (context) => const MisCuriososScreen()),
        (Route<dynamic> route) => false,
      );
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¡Curioso creado!'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Personas que contestarán: ${curioso.maxReceptores}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 10),
            const Text('Comparte este enlace:'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.grey[200],
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                link,
                style: const TextStyle(color: Colors.blue, fontSize: 12),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              irAMisCuriosos();
            },
            child: const Text('Cerrar'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              try {
                await Share.share(
                  mensaje,
                  subject: '¡Contesta mi curioso!',
                );
              } catch (e) {
                await Clipboard.setData(ClipboardData(text: mensaje));
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('📋 Enlace copiado. Pégalo donde quieras.'),
                      backgroundColor: Colors.green,
                    ),
                  );
                }
              }
              if (mounted) {
                Navigator.pop(dialogContext);
                irAMisCuriosos();
              }
            },
            icon: const Icon(Icons.share),
            label: const Text('Compartir'),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
          ),
        ],
      ),
    );
  }

  void _mostrarMensaje(String mensaje) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(mensaje)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bloqueado = _preguntasModificadas.length >= maxEdiciones;

    final List<Widget> paginas = [
      _buildPortadaAzul(),
      _buildHojaReglasYPreguntas(bloqueado),
    ];

    return Scaffold(
      backgroundColor: Colors.transparent,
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
        title: const Text('Crear Curioso', style: TextStyle(color: Colors.white)),
        actions: [
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return Transform.scale(
                scale: 0.8,
                child: Switch(
                  value: valor,
                  activeColor: Colors.amber,
                  activeTrackColor: Colors.deepPurple.shade200,
                  inactiveThumbColor: Colors.grey.shade400,
                  inactiveTrackColor: Colors.grey.shade300,
                  onChanged: (v) => _letraManuscrita.value = v,
                ),
              );
            },
          ),
          const SizedBox(width: 10),
        ],
      ),
      body: Center(
        child: Container(
          margin: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Colors.transparent,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 20,
                spreadRadius: 5,
              ),
            ],
          ),
          child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : PageFlipWidget(
                  key: _pageFlipKey, // AQUI USAMOS LA LLAVE GLOBAL
                  backgroundColor: Colors.transparent,
                  lastPage: Container(
                    color: const Color(0xFFFFF8DC),
                    child: const Center(
                      child: Text(
                        'Fin del Curioso',
                        style: TextStyle(fontFamily: 'cursive', fontSize: 24, color: Colors.deepPurple),
                      ),
                    ),
                  ),
                  children: paginas,
                ),
        ),
      ),
    );
  }

  Widget _buildPortadaAzul() {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/portada_azul.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.only(left: 40, top: 80, right: 40, bottom: 40),
        children: [
          const SizedBox(height: 40),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return Text(
                'Nombre del Curioso',
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
              );
            },
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return TextField(
                controller: _nombreCuriosoController,
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Ej: Cumpleaños de Ale',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              );
            },
          ),
          const SizedBox(height: 30),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return Text(
                'Personas que contestarán',
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
              );
            },
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return TextField(
                controller: _maxReceptoresController,
                keyboardType: TextInputType.number,
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 16),
                decoration: InputDecoration(
                  hintText: 'Ej: 3',
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              );
            },
          ),
          const SizedBox(height: 40),
          const Center(
            child: Column(
              children: [
                Icon(Icons.touch_app, size: 40, color: Colors.deepPurple),
                SizedBox(height: 10),
                Text(
                  'Desliza para empezar →',
                  style: TextStyle(fontSize: 16, color: Colors.black54),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHojaReglasYPreguntas(bool bloqueado) {
    return Container(
      decoration: const BoxDecoration(
        image: DecorationImage(
          image: AssetImage('assets/images/hoja_cuadriculada.png'),
          fit: BoxFit.cover,
        ),
      ),
      child: ListView(
        padding: const EdgeInsets.only(left: 50, top: 40, right: 30, bottom: 40),
        children: [
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return Text(
                'Información básica',
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 24, fontWeight: FontWeight.bold),
              );
            },
          ),
          const SizedBox(height: 15),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return TextField(
                controller: _nombreController,
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 16),
                decoration: const InputDecoration(labelText: 'Tu nombre', prefixIcon: Icon(Icons.person), filled: true, fillColor: Colors.white),
              );
            },
          ),
          const SizedBox(height: 15),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return TextField(
                controller: _emailController,
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 16),
                decoration: const InputDecoration(labelText: 'Tu email (opcional)', prefixIcon: Icon(Icons.email), filled: true, fillColor: Colors.white),
              );
            },
          ),
          const SizedBox(height: 25),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: bloqueado ? Colors.green.shade50 : Colors.blue.shade50,
              border: Border.all(color: bloqueado ? Colors.green.shade700 : Colors.blue.shade700),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ValueListenableBuilder<bool>(
              valueListenable: _letraManuscrita,
              builder: (context, valor, child) {
                return Text(
                  bloqueado 
                      ? '✅ Ediciones completadas.' 
                      : 'Las preguntas son modificables: ${_preguntasModificadas.length}/$maxEdiciones',
                  style: TextStyle(
                    fontFamily: valor ? 'cursive' : 'Roboto',
                    color: bloqueado ? Colors.green.shade900 : Colors.blue.shade900, 
                    fontWeight: FontWeight.bold
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return Text(
                'Edita las preguntas (máx $maxEdiciones):',
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 20, fontWeight: FontWeight.bold),
              );
            },
          ),
          const SizedBox(height: 10),
          ...List.generate(10, (i) => _buildPreguntaYRespuesta(i, bloqueado)),
          const SizedBox(height: 30),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _crearYCompartir,
              icon: const Icon(Icons.share, color: Colors.white),
              label: const Text('Crear y Compartir', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple, padding: const EdgeInsets.symmetric(vertical: 18)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreguntaYRespuesta(int index, bool bloqueado) {
    final bool estaModificada = _preguntasModificadas.contains(index);
    final bool campoBloqueado = bloqueado && !estaModificada;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: campoBloqueado ? Colors.grey : Colors.deepPurple,
                child: Text('${index + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _letraManuscrita,
                  builder: (context, valor, child) {
                    return TextField(
                      controller: _preguntasControllers[index],
                      focusNode: _focusNodes[index],
                      readOnly: campoBloqueado,
                      style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 14, fontWeight: FontWeight.bold),
                      decoration: const InputDecoration(
                        hintText: 'Pregunta',
                        isDense: true,
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ValueListenableBuilder<bool>(
            valueListenable: _letraManuscrita,
            builder: (context, valor, child) {
              return TextField(
                controller: _respuestasControllers[index],
                style: TextStyle(fontFamily: valor ? 'cursive' : 'Roboto', fontSize: 14),
                decoration: const InputDecoration(
                  labelText: 'Tu respuesta',
                  isDense: true,
                  border: OutlineInputBorder(),
                  prefixIcon: Icon(Icons.edit_note, color: Colors.green),
                  filled: true,
                  fillColor: Colors.white,
                ),
                maxLines: 2,
              );
            },
          ),
        ],
      ),
    );
  }
}