import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'package:clinic_ui_widgets/theme/app_colors.dart';
import 'package:clinic_ui_widgets/theme/app_spacing.dart';
import '../services/api_telehealth_service.dart';

/// In-app teleconsultation room. The doctor acts as the WebRTC caller and
/// can chart clinical notes alongside the video on wide layouts.
class TelehealthScreen extends StatefulWidget {
  const TelehealthScreen({
    super.key,
    required this.sessionId,
    this.isCaller = true,
  });

  final String sessionId;
  final bool isCaller;

  @override
  State<TelehealthScreen> createState() => _TelehealthScreenState();
}

class _TelehealthScreenState extends State<TelehealthScreen> {
  final ApiTelehealthService _service = ApiTelehealthService();
  final RTCVideoRenderer _localRenderer = RTCVideoRenderer();
  final RTCVideoRenderer _remoteRenderer = RTCVideoRenderer();
  final TextEditingController _notesController = TextEditingController();

  RTCPeerConnection? _peerConnection;
  MediaStream? _localStream;
  WebSocketChannel? _channel;

  bool _micEnabled = true;
  bool _cameraEnabled = true;
  bool _remoteConnected = false;
  String _statusLabel = 'Connecting…';

  static const Map<String, dynamic> _iceConfig = {
    'iceServers': [
      {'urls': 'stun:stun.l.google.com:19302'},
    ],
  };

  @override
  void initState() {
    super.initState();
    _initCall();
  }

  Future<void> _initCall() async {
    await _localRenderer.initialize();
    await _remoteRenderer.initialize();

    try {
      _localStream = await navigator.mediaDevices.getUserMedia({
        'audio': true,
        'video': {'facingMode': 'user'},
      });
      _localRenderer.srcObject = _localStream;

      final pc = await createPeerConnection(_iceConfig);
      _peerConnection = pc;

      for (final track in _localStream!.getTracks()) {
        await pc.addTrack(track, _localStream!);
      }

      pc.onTrack = (event) {
        if (event.streams.isNotEmpty) {
          setState(() {
            _remoteRenderer.srcObject = event.streams.first;
            _remoteConnected = true;
            _statusLabel = 'Connected';
          });
        }
      };

      pc.onIceCandidate = (candidate) {
        _send({
          'type': 'candidate',
          'candidate': candidate.candidate,
          'sdpMid': candidate.sdpMid,
          'sdpMLineIndex': candidate.sdpMLineIndex,
        });
      };

      await _connectSignaling();
      setState(() => _statusLabel = 'Waiting for other participant…');
    } catch (e) {
      setState(() => _statusLabel = 'Could not start call: $e');
    }
  }

  Future<void> _connectSignaling() async {
    final uri = await _service.signalingUri(widget.sessionId);
    final channel = WebSocketChannel.connect(uri);
    _channel = channel;

    channel.stream.listen(
      (raw) => _onSignal(raw),
      onError: (_) => setState(() => _statusLabel = 'Signaling error'),
      onDone: () {
        if (mounted && !_remoteConnected) {
          setState(() => _statusLabel = 'Signaling closed');
        }
      },
    );
  }

  Future<void> _onSignal(dynamic raw) async {
    final pc = _peerConnection;
    if (pc == null) return;

    Map<String, dynamic> message;
    try {
      final decoded = jsonDecode(raw as String);
      if (decoded is! Map<String, dynamic>) return;
      message = decoded;
    } catch (_) {
      return;
    }

    switch (message['type']) {
      case 'peer-joined':
        if (widget.isCaller) {
          final offer = await pc.createOffer();
          await pc.setLocalDescription(offer);
          _send({'type': 'offer', 'sdp': offer.sdp});
        }
        break;
      case 'offer':
        await pc.setRemoteDescription(
          RTCSessionDescription(message['sdp'] as String?, 'offer'),
        );
        final answer = await pc.createAnswer();
        await pc.setLocalDescription(answer);
        _send({'type': 'answer', 'sdp': answer.sdp});
        break;
      case 'answer':
        await pc.setRemoteDescription(
          RTCSessionDescription(message['sdp'] as String?, 'answer'),
        );
        break;
      case 'candidate':
        await pc.addCandidate(
          RTCIceCandidate(
            message['candidate'] as String?,
            message['sdpMid'] as String?,
            message['sdpMLineIndex'] as int?,
          ),
        );
        break;
      case 'peer-left':
        setState(() {
          _remoteConnected = false;
          _statusLabel = 'Other participant left';
        });
        break;
    }
  }

  void _send(Map<String, dynamic> message) {
    _channel?.sink.add(jsonEncode(message));
  }

  void _toggleMic() {
    setState(() => _micEnabled = !_micEnabled);
    _localStream?.getAudioTracks().forEach((t) => t.enabled = _micEnabled);
  }

  void _toggleCamera() {
    setState(() => _cameraEnabled = !_cameraEnabled);
    _localStream?.getVideoTracks().forEach((t) => t.enabled = _cameraEnabled);
  }

  Future<void> _endCall() async {
    await _service.endSession(widget.sessionId);
    if (mounted) {
      Navigator.of(context).pop(_notesController.text);
    }
  }

  @override
  void dispose() {
    _channel?.sink.close();
    _localStream?.getTracks().forEach((t) => t.stop());
    _localStream?.dispose();
    _peerConnection?.close();
    _localRenderer.dispose();
    _remoteRenderer.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Widget _buildVideoArea() {
    return Stack(
      children: [
        Positioned.fill(
          child: ColoredBox(
            color: Colors.black87,
            child: _remoteConnected
                ? RTCVideoView(
                    _remoteRenderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  )
                : Center(
                    child: Text(
                      _statusLabel,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  ),
          ),
        ),
        Positioned(
          right: AppSpacing.md,
          top: AppSpacing.md,
          width: 110,
          height: 150,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: ColoredBox(
              color: Colors.black54,
              child: RTCVideoView(_localRenderer, mirror: true),
            ),
          ),
        ),
        Positioned(
          bottom: AppSpacing.lg,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FloatingActionButton(
                heroTag: 'mic',
                backgroundColor: _micEnabled ? Colors.white : AppColors.error,
                foregroundColor: _micEnabled ? Colors.black87 : Colors.white,
                onPressed: _toggleMic,
                child: Icon(_micEnabled ? Icons.mic : Icons.mic_off),
              ),
              const SizedBox(width: AppSpacing.md),
              FloatingActionButton(
                heroTag: 'end',
                backgroundColor: AppColors.error,
                foregroundColor: Colors.white,
                onPressed: _endCall,
                child: const Icon(Icons.call_end),
              ),
              const SizedBox(width: AppSpacing.md),
              FloatingActionButton(
                heroTag: 'cam',
                backgroundColor: _cameraEnabled ? Colors.white : AppColors.error,
                foregroundColor: _cameraEnabled ? Colors.black87 : Colors.white,
                onPressed: _toggleCamera,
                child: Icon(_cameraEnabled ? Icons.videocam : Icons.videocam_off),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNotesPanel() {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Consultation Notes',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: TextField(
              controller: _notesController,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              decoration: const InputDecoration(
                hintText: 'Chart clinical notes during the call…',
                border: OutlineInputBorder(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      appBar: AppBar(title: const Text('Teleconsultation')),
      body: widget.isCaller && isWide
          ? Row(
              children: [
                Expanded(flex: 3, child: _buildVideoArea()),
                SizedBox(width: 360, child: _buildNotesPanel()),
              ],
            )
          : _buildVideoArea(),
    );
  }
}
