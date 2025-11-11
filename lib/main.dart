import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:vector_math/vector_math_64.dart' show Vector3, Matrix4;

void main() => runApp(MyApp());

class CanvasItem {
  String id;
  String type;
  String? text;
  String? imagePath;
  Offset center;
  double rotation;
  double scale;
  double fontSize;
  String fontFamily;
  Color color;
  bool selected;
  CanvasItem({
    required this.id,
    required this.type,
    this.text,
    this.imagePath,
    required this.center,
    this.rotation = 0,
    this.scale = 1,
    this.fontSize = 24,
    this.fontFamily = 'Default',
    this.color = Colors.black,
    this.selected = false,
  });

  Map toMap() => {
        'id': id,
        'type': type,
        'text': text,
        'imagePath': imagePath,
        'center': {'dx': center.dx, 'dy': center.dy},
        'rotation': rotation,
        'scale': scale,
        'fontSize': fontSize,
        'fontFamily': fontFamily,
        'color': color.value,
        'selected': selected,
      };

  factory CanvasItem.fromMap(Map m) => CanvasItem(
        id: m['id'],
        type: m['type'],
        text: m['text'],
        imagePath: m['imagePath'],
        center: Offset(
          (m['center']['dx'] as num).toDouble(),
          (m['center']['dy'] as num).toDouble(),
        ),
        rotation: (m['rotation'] as num).toDouble(),
        scale: (m['scale'] as num).toDouble(),
        fontSize: (m['fontSize'] as num).toDouble(),
        fontFamily: m['fontFamily'] ?? 'Default',
        color: Color(m['color']),
        selected: m['selected'] ?? false,
      );
}

class MyApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Canvas Editor',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(primarySwatch: Colors.blue),
      home: IntroScreen(),
    );
  }
}

class IntroScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Canvas Editor',
                  style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 12),
                Text(
                  'Create posters and images quickly',
                  style: TextStyle(fontSize: 16),
                  textAlign: TextAlign.center,
                ),
                SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CanvasEditor()),
                  ),
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                    child: Text('Start'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CanvasEditor extends StatefulWidget {
  @override
  _CanvasEditorState createState() => _CanvasEditorState();
}

class _CanvasEditorState extends State<CanvasEditor> {
  final GlobalKey canvasKey = GlobalKey();
  final double canvasWidth = 800;
  final double canvasHeight = 600;
  final TransformationController _transformationController =
      TransformationController();
  final ImagePicker _picker = ImagePicker();
  List<CanvasItem> items = [];
  List<String> history = [];
  int historyIndex = -1;
  String? selectedId;
  double defaultFontSize = 32;
  String defaultFontFamily = 'Default';
  final List<double> fontSizes = [12, 16, 20, 24, 28, 32, 40, 48];
  final List<String> fontFamilies = [
    'Default',
    'Serif',
    'Monospace',
    'Cursive',
  ];

  @override
  void initState() {
    super.initState();
    pushHistory();
  }

  void pushHistory() {
    final snap = jsonEncode(items.map((e) => e.toMap()).toList());
    if (historyIndex < history.length - 1)
      history = history.sublist(0, historyIndex + 1);
    history.add(snap);
    historyIndex = history.length - 1;
  }

  void undo() {
    if (historyIndex > 0) {
      historyIndex--;
      restoreFromSnapshot(history[historyIndex]);
    }
  }

  void redo() {
    if (historyIndex < history.length - 1) {
      historyIndex++;
      restoreFromSnapshot(history[historyIndex]);
    }
  }

  void restoreFromSnapshot(String snap) {
    final List parsed = jsonDecode(snap);
    items = parsed.map((e) => CanvasItem.fromMap(e)).toList();
    setState(() {});
  }

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  Offset _canvasCenterLocal() {
    final box = canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return Offset(canvasWidth / 2, canvasHeight / 2);
    final globalCenter = box.localToGlobal(box.size.center(Offset.zero));
    return _globalToLocalCanvas(globalCenter);
  }

  void addText(String text) {
    final item = CanvasItem(
      id: newId(),
      type: 'text',
      text: text,
      center: _canvasCenterLocal(),
      fontSize: defaultFontSize,
      fontFamily: defaultFontFamily,
      color: Colors.black,
      scale: 1,
    );
    items.add(item);
    selectItem(item.id);
    pushHistory();
    setState(() {});
  }

  Future<void> addImageFromGallery() async {
    final XFile? f = await _picker.pickImage(source: ImageSource.gallery);
    if (f == null) return;
    final item = CanvasItem(
      id: newId(),
      type: 'image',
      imagePath: f.path,
      center: _canvasCenterLocal(),
      scale: 1,
    );
    items.add(item);
    selectItem(item.id);
    pushHistory();
    setState(() {});
  }

  void selectItem(String? id) {
    selectedId = id;
    for (var it in items) it.selected = it.id == id;
    if (selectedId != null) {
      final it = items.firstWhere((e) => e.id == selectedId);
      if (it.type == 'text') {
        defaultFontSize = it.fontSize;
        defaultFontFamily = it.fontFamily;
      }
    }
    setState(() {});
  }

  void deleteItem(String id) {
    items.removeWhere((e) => e.id == id);
    selectedId = null;
    pushHistory();
    setState(() {});
  }

  void duplicateItem(CanvasItem it) {
    final copy = CanvasItem.fromMap(it.toMap());
    copy.id = newId();
    copy.center = it.center + Offset(40, 40);
    items.add(copy);
    selectItem(copy.id);
    pushHistory();
    setState(() {});
  }

  Rect itemBounds(CanvasItem it) {
    if (it.type == 'text') {
      final tp = TextPainter(
        text: TextSpan(
          text: it.text,
          style: TextStyle(fontSize: it.fontSize),
        ),
        textDirection: TextDirection.ltr,
      );
      tp.layout();
      final w = tp.width * it.scale;
      final h = tp.height * it.scale;
      return Rect.fromCenter(center: it.center, width: w + 20, height: h + 20);
    }
    final w = 200 * it.scale;
    final h = 200 * it.scale;
    return Rect.fromCenter(center: it.center, width: w, height: h);
  }

  Future<String?> exportPng({double pixelRatio = 2.0}) async {
    try {
      final boundary =
          canvasKey.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: pixelRatio);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      final buffer = byteData!.buffer;
      final dir = await getTemporaryDirectory();
      final file = await File(
        '${dir.path}/canvas_${DateTime.now().millisecondsSinceEpoch}.png',
      ).writeAsBytes(buffer.asUint8List());
      return file.path;
    } catch (e) {
      return null;
    }
  }

  void _showExportFormatDialog() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Export as'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              title: Text('Image (PNG)'),
              onTap: () => Navigator.of(c).pop('png'),
            ),
            ListTile(
              title: Text('Project (JSON)'),
              onTap: () => Navigator.of(c).pop('json'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(), child: Text('Cancel')),
        ],
      ),
    );

    if (choice == null) return;

    if (choice == 'png') {
      final path = await exportPng(pixelRatio: 3.0);
      if (path != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported PNG to $path')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PNG export failed')));
      }
      return;
    }

    if (choice == 'json') {
      try {
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/canvas_project_${DateTime.now().millisecondsSinceEpoch}.json');
        final data = jsonEncode(items.map((e) => e.toMap()).toList());
        await file.writeAsString(data);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Exported JSON to ${file.path}')));
      } catch (e) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('JSON export failed')));
      }
      return;
    }
  }

  void _showAddTextDialog() {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Add text'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) {
            final t = v.trim();
            if (t.isNotEmpty) {
              addText(t);
              Navigator.of(c).pop();
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(c).pop(),
            child: Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final t = ctrl.text.trim();
              if (t.isNotEmpty) addText(t);
              Navigator.of(c).pop();
            },
            child: Text('Add'),
          ),
        ],
      ),
    );
  }

  Offset _globalToLocalCanvas(Offset globalPoint) {
    final box = canvasKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return Offset.zero;
    final local = box.globalToLocal(globalPoint);
    final Matrix4 matrix = _transformationController.value;
    final Matrix4 inverse = Matrix4.copy(matrix)..invert();
    final Vector3 v = inverse.transform3(Vector3(local.dx, local.dy, 0));
    return Offset(v.x, v.y);
  }

  Offset _clampCenterToCanvas(Offset center, Rect bounds) {
    final halfW = bounds.width / 2;
    final halfH = bounds.height / 2;
    final dx = center.dx.clamp(halfW, canvasWidth - halfW);
    final dy = center.dy.clamp(halfH, canvasHeight - halfH);
    return Offset(dx, dy);
  }

  void _applyFontSizeToSelection(double size) {
    if (selectedId != null) {
      final it = items.firstWhere((e) => e.id == selectedId);
      if (it.type == 'text') {
        it.fontSize = size;
        pushHistory();
        setState(() {});
      } else {
        defaultFontSize = size;
      }
    } else {
      defaultFontSize = size;
    }
  }

  void _applyFontFamilyToSelection(String family) {
    if (selectedId != null) {
      final it = items.firstWhere((e) => e.id == selectedId);
      if (it.type == 'text') {
        it.fontFamily = family;
        pushHistory();
        setState(() {});
      } else {
        defaultFontFamily = family;
      }
    } else {
      defaultFontFamily = family;
    }
  }

  TextStyle _textStyleForItem(CanvasItem it) {
    switch (it.fontFamily) {
      case 'Serif':
        return TextStyle(
          fontSize: it.fontSize * it.scale,
          fontFamily: 'Times New Roman',
          color: it.color,
        );
      case 'Monospace':
        return TextStyle(
          fontSize: it.fontSize * it.scale,
          fontFamily: 'monospace',
          color: it.color,
        );
      case 'Cursive':
        return TextStyle(
          fontSize: it.fontSize * it.scale,
          fontFamily: 'cursive',
          color: it.color,
        );
      default:
        return TextStyle(fontSize: it.fontSize * it.scale, color: it.color);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Editor'),
        actions: [
          IconButton(
            icon: Icon(Icons.text_fields),
            onPressed: _showAddTextDialog,
          ),
          IconButton(icon: Icon(Icons.undo), onPressed: undo),
          IconButton(icon: Icon(Icons.redo), onPressed: redo),
          IconButton(
            icon: Icon(Icons.save_alt),
            onPressed: _showExportFormatDialog,
          ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(height: 12),
          Expanded(
            child: Center(
              child: Container(
                width: canvasWidth + 40,
                height: canvasHeight + 40,
                color: Colors.grey[300],
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 0.5,
                  maxScale: 4.0,
                  boundaryMargin: EdgeInsets.all(1000),
                  child: Center(
                    child: RepaintBoundary(
                      key: canvasKey,
                      child: Container(
                        width: canvasWidth,
                        height: canvasHeight,
                        color: Colors.white,
                        child: Stack(
                          children: items
                              .map((it) => _buildItemWidget(it))
                              .toList(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(height: 4),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                DropdownButton<double>(
                  value: defaultFontSize,
                  items: fontSizes
                      .map(
                        (s) => DropdownMenuItem(
                          value: s,
                          child: Text(s.toInt().toString()),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    _applyFontSizeToSelection(v);
                  },
                  hint: Text('Font size'),
                ),
                DropdownButton<String>(
                  value: defaultFontFamily,
                  items: fontFamilies
                      .map((f) => DropdownMenuItem(value: f, child: Text(f)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    _applyFontFamilyToSelection(v);
                  },
                  hint: Text('Font'),
                ),
                IconButton(
                  icon: Icon(Icons.image),
                  onPressed: addImageFromGallery,
                ),
                IconButton(
                  icon: Icon(Icons.content_copy),
                  onPressed: () {
                    if (selectedId != null) {
                      final it = items.firstWhere((e) => e.id == selectedId);
                      duplicateItem(it);
                    }
                  },
                ),
              ],
            ),
          ),
          SizedBox(height: 12),
        ],
      ),
    );
  }

  Widget _buildItemWidget(CanvasItem it) {
    final bounds = itemBounds(it);
    final left = it.center.dx - bounds.width / 2;
    final top = it.center.dy - bounds.height / 2;
    return Positioned(
      left: left,
      top: top,
      width: bounds.width,
      height: bounds.height,
      child: GestureDetector(
        onTap: () => selectItem(it.id),
        onLongPress: () => deleteItem(it.id),
        onScaleStart: (_) {},
        onScaleUpdate: (d) {
          if (d.pointerCount == 1) {
            final globalFocal = d.focalPoint;
            final scenePoint = _globalToLocalCanvas(globalFocal);
            final newCenter = _clampCenterToCanvas(scenePoint, bounds);
            it.center = newCenter;
          } else {
            it.scale = (it.scale * d.scale).clamp(0.3, 6.0);
            it.rotation += d.rotation;
          }
          setState(() {});
        },
        onScaleEnd: (_) => pushHistory(),
        child: Transform.rotate(
          angle: it.rotation,
          child: Container(
            width: bounds.width,
            height: bounds.height,
            alignment: Alignment.center,
            decoration: it.selected
                ? BoxDecoration(
                    border: Border.all(color: Colors.blueAccent, width: 2),
                  )
                : null,
            child: it.type == 'text'
                ? Text(
                    it.text ?? '',
                    textAlign: TextAlign.center,
                    style: _textStyleForItem(it),
                  )
                : (it.imagePath != null
                    ? Image.file(
                        File(it.imagePath!),
                        fit: BoxFit.contain,
                        width: bounds.width,
                        height: bounds.height,
                      )
                    : SizedBox()),
          ),
        ),
      ),
    );
  }
}
