import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:mcp_server/mcp_server.dart';

import 'serve_bundle.dart';

/// twohand_server — the two-hand control of a small hydraulic press.
///
/// Two buttons keep both hands away from the tool only if both are pressed
/// for each stroke. One button taped down turns it back into a one-hand
/// press. So the press controller runs the press only while both are held
/// and the second went down within 0.5 s of the first; letting go of either
/// stops it, and the next stroke needs both released first. The timing and
/// the refusals come from the controller, not from this server or the screen.
/// The controller is `../press/press`, a C stand-in — there is no hardware.
/// The buttons on the screen stand in for the operator's hands and are
/// labelled so.
void main(List<String> args) async {
  // Relative paths below are the server folder's, wherever the server is started from.
  Directory.current = File.fromUri(Platform.script).parent.parent;
  const config = McpServerConfig(
    name: 'Two Hand',
    version: '1.0.0',
    capabilities: ServerCapabilities(
      tools: ToolsCapability(listChanged: true),
      resources: ResourcesCapability(listChanged: true, subscribe: true),
    ),
  );
  final server = McpServer.createServer(config);
  final press = TwoHandServer(server)..register();
  registerBundleUi(server, '../two_hand.mbd');
  final transport = McpServer.createStdioTransport().get();
  server.connect(transport);
  await press.start('../press/press');
  // A stdio server lives as long as its client: when the client closes
  // the connection, the process ends with it.
  await transport.onClose;
  exit(0);
}

class TwoHandServer {
  TwoHandServer(this.server);

  final Server server;

  static const _uri = 'shop://press-1';
  static const _actions = {'left down', 'left up', 'right down', 'right up'};

  late Process _proc;
  var _press = '?';
  var _left = false;
  var _right = false;
  final _log = <String>[];

  Future<void> start(String path) async {
    _proc = await Process.start(path, const []);
    _proc.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      final m = jsonDecode(line) as Map;
      if (m.containsKey('event')) {
        _log.add('controller: ${m['event']}');
        if ((m['event'] as String).startsWith('running')) _press = 'running';
        if ((m['event'] as String).startsWith('stopped')) _press = 'stopped';
      } else {
        _press = m['press'] as String;
        _left = m['left'] == 1;
        _right = m['right'] == 1;
      }
      server.notifyResourceUpdated(_uri);
    });
  }

  Map<String, Object> state() => {
        'press': _press == '?' ? 'waiting for the controller' : 'press ${_press.toUpperCase()}',
        'running': _press == 'running',
        'buttons': 'left ${_left ? 'held' : 'up'} · right ${_right ? 'held' : 'up'}',
        'log': [for (final l in _log) {'line': l}],
        'source': 'C stand-in press controller, no hardware',
      };

  void register() {
    server.addResource(
      uri: _uri,
      name: 'Press 1',
      description: 'Press, buttons and the controller decisions',
      mimeType: 'application/json',
      handler: (uri, params) async => ReadResourceResult(contents: [
        ResourceContentInfo(uri: _uri, mimeType: 'application/json', text: jsonEncode(state())),
      ]),
    );
    server.addTool(
      name: 'press.state',
      description: 'The press, as the resource shows it',
      inputSchema: const {'type': 'object', 'properties': {}},
      handler: (args) async => CallToolResult(content: [TextContent(text: jsonEncode(state()))]),
    );
    server.addTool(
      name: 'press.hands',
      description: 'Stand-in: the operator presses or releases buttons, in order',
      inputSchema: const {
        'type': 'object',
        'properties': {'actions': {'type': 'array', 'items': {'type': 'string'}}},
      },
      handler: (args) async {
        final actions = [for (final a in args['actions'] as List) a as String];
        final bad = actions.where((a) => !_actions.contains(a)).toList();
        if (bad.isEmpty) {
          for (final a in actions) {
            _proc.stdin.writeln(a);
          }
        }
        return CallToolResult(content: [
          TextContent(text: jsonEncode({...state(), 'notice': bad.isEmpty ? '' : 'refused: unknown action "${bad.first}"'}))
        ]);
      },
    );
  }
}
