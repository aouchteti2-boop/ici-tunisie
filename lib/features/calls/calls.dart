import '../guest/visitor.dart' show requireAccount;
import 'dart:async';

import 'package:flutter/material.dart';
import 'call_icons.dart';
import 'callkit.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/acting_shop.dart' show myUidOrNull;
import '../../core/config.dart';
import '../../core/l10n.dart';
import '../../core/lena_route.dart';
import '../../core/notifier.dart';
import '../../core/widgets.dart';

/// Appels gratuits Lena : la voix passe directement d'un téléphone à l'autre (WebRTC).
/// Connexion : serveurs STUN publics de Google + relais gratuit Open Relay quand le réseau bloque.
/// Les messages de connexion (offre, réponse, candidats) passent par la table lena_call_signals.
const _iceServers = {
  'iceServers': [
    {'urls': ['stun:stun.l.google.com:19302', 'stun:stun1.l.google.com:19302']},
    {
      'urls': [
        'turn:openrelay.metered.ca:80',
        'turn:openrelay.metered.ca:443',
        'turn:openrelay.metered.ca:443?transport=tcp',
      ],
      'username': 'openrelayproject',
      'credential': 'openrelayproject',
    },
  ],
};

const _blue = Color(0xFF1565D8);
const _orange = Color(0xFFF2551D);
const _ink = Color(0xFF0B1F3A);
const _green = Color(0xFF16A34A);
const _red = Color(0xFFDC2626);

class LenaCalls {
  /// Écran d'appel déjà ouvert (un seul appel à la fois)
  static String? activeCall;
  static VoidCallback? _acceptActive;
  static VoidCallback? _closeActive;

  /// Appeler quelqu'un gratuitement depuis l'app
  static Future<void> call(BuildContext context, String userId, {String? name, String? reason}) async {
    if (!await requireAccount(context, 'acc_why_calls')) return;
    if (!context.mounted) return;
    if (userId == myUidOrNull) return;
    try {
      final id = await supabase.rpc('call_start', params: {'p_callee': userId, 'p_context': reason}) as String;
      if (!context.mounted) return;
      await Navigator.push(context, LenaRoute(builder: (_) => CallScreen(callId: id, outgoing: true, name: name)));
    } catch (e) {
      if (context.mounted) {
        final m = e is PostgrestException ? e.message : '';
      showMsg(context, m == 'BUSY' ? tr('call_busy') : (m.isNotEmpty ? m : tr('call_failed')), error: true);
      }
    }
  }

  /// Appel entrant (notification en direct, touchée, ou « Répondre » sur l'écran d'appel du téléphone)
  static Future<void> incoming(String callId, {bool autoAccept = false}) async {
    if (activeCall == callId) {
      if (autoAccept) _acceptActive?.call();
      return;
    }
    // Android en arrière-plan : c'est l'écran d'appel du téléphone qui sonne
    if (!autoAccept && CallKit.available && WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final nav = appNavigatorKey.currentState;
    if (nav == null) return;
    try {
      final c = await supabase.rpc('call_get', params: {'p_call': callId});
      if (c is! Map || c['status'] != 'ringing' || c['i_am_caller'] == true) {
        CallKit.end(callId);
        return;
      }
      if (activeCall == callId) return;
      nav.push(LenaRoute(
          builder: (_) => CallScreen(
              callId: callId, outgoing: false, name: '${c['other_name'] ?? ''}', autoAccept: autoAccept)));
    } catch (_) {}
  }

  /// « Refuser » touché sur l'écran d'appel du téléphone
  static Future<void> declineFromNative(String callId) async {
    try {
      await supabase.rpc('call_set', params: {'p_call': callId, 'p_status': 'declined'});
    } catch (_) {}
    if (activeCall == callId) _closeActive?.call();
  }
}

/// Bouton rond générique (appel gratuit, message dans l'app…)
class RoundAction extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;
  const RoundAction({super.key, required this.icon, required this.color, required this.tooltip, required this.onTap});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: Material(
          color: color,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: color.withValues(alpha: 0.4),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, color: Colors.white, size: 22)),
          ),
        ),
      );
}

/// Petit bouton rond bleu « Message dans l'app »
class InAppMessageButton extends StatelessWidget {
  final Future<void> Function() onTap;
  const InAppMessageButton({super.key, required this.onTap});
  @override
  Widget build(BuildContext context) =>
      RoundAction(icon: Icons.chat_bubble_rounded, color: _blue, tooltip: tr('msg_in_app'), onTap: () => onTap());
}

/// Petit bouton rond « Appeler gratuitement »
class FreeCallButton extends StatelessWidget {
  final String userId;
  final String? name;
  final String? reason;
  final bool dark;
  const FreeCallButton({super.key, required this.userId, this.name, this.reason, this.dark = false});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: tr('call_free'),
        child: Material(
          color: _green,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: _green.withValues(alpha: 0.4),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => LenaCalls.call(context, userId, name: name, reason: reason),
            child: const SizedBox(
              width: 44,
              height: 44,
              child: Icon(Icons.call_rounded, color: Colors.white, size: 22),
            ),
          ),
        ),
      );
}

class CallScreen extends StatefulWidget {
  final String callId;
  final bool outgoing;
  final String? name;
  final bool autoAccept;
  const CallScreen({super.key, required this.callId, required this.outgoing, this.name, this.autoAccept = false});
  @override
  State<CallScreen> createState() => _CallScreenState();
}

class _CallScreenState extends State<CallScreen> {
  RTCPeerConnection? _pc;
  MediaStream? _local;
  final _remote = RTCVideoRenderer();
  RealtimeChannel? _channel;
  final _seen = <int>{};
  final _pendingIce = <RTCIceCandidate>[];
  bool _remoteSet = false;
  String _status = 'ringing';
  String _name = '';
  bool _muted = false;
  bool _speaker = false;
  bool _closing = false;
  DateTime? _since;
  Timer? _tick;
  Timer? _timeout;
  Timer? _ping;
  Timer? _stats;
  // Qualité : good / weak / reconnecting
  String _quality = 'good';
  int _lastLost = 0, _lastRecv = 0;

  @override
  void initState() {
    super.initState();
    LenaCalls.activeCall = widget.callId;
    LenaCalls._acceptActive = () {
      if (_status == 'ringing' && !_accepting) _accept();
    };
    LenaCalls._closeActive = () => _close();
    _ping = Timer.periodic(const Duration(seconds: 20), (_) {
      supabase.rpc('call_ping', params: {'p_call': widget.callId}).catchError((_) => null);
    });
    _name = widget.name ?? '';
    _remote.initialize();
    _listen();
    if (widget.outgoing) {
      _startCaller();
      _timeout = Timer(const Duration(seconds: 45), () {
        if (_status == 'ringing') _hangUp();
      });
    } else if (widget.autoAccept) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _accept());
    } else {
      InAppNotifier.i.ringUrgent();
      _timeout = Timer(const Duration(seconds: 45), () {
        if (_status == 'ringing' && mounted) _close();
      });
    }
    if (_name.isEmpty) {
      supabase.rpc('call_get', params: {'p_call': widget.callId}).then((c) {
        if (c is Map && mounted) setState(() => _name = '${c['other_name'] ?? ''}');
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    InAppNotifier.i.stopRinging();
    if (LenaCalls.activeCall == widget.callId) {
      LenaCalls.activeCall = null;
      LenaCalls._acceptActive = null;
      LenaCalls._closeActive = null;
    }
    if (!widget.outgoing) CallKit.end(widget.callId);
    _ping?.cancel();
    _stats?.cancel();
    _tick?.cancel();
    _timeout?.cancel();
    final ch = _channel;
    if (ch != null) supabase.removeChannel(ch);
    _local?.getTracks().forEach((t) => t.stop());
    _local?.dispose();
    _pc?.close();
    _remote.srcObject = null;
    _remote.dispose();
    super.dispose();
  }

  // ---- Écoute : état de l'appel + messages de connexion de l'autre téléphone
  void _listen() {
    _channel = supabase
        .channel('call-${widget.callId}')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'lena_calls',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: widget.callId),
          callback: (p) => _onStatus('${p.newRecord['status']}'),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'lena_call_signals',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'call_id', value: widget.callId),
          callback: (p) => _onSignal(Map<String, dynamic>.from(p.newRecord)),
        )
        .subscribe();
  }

  Future<void> _pullSignals() async {
    try {
      final rows = await supabase.from('lena_call_signals').select().eq('call_id', widget.callId).order('id');
      for (final r in rows) {
        await _onSignal(Map<String, dynamic>.from(r));
      }
    } catch (_) {}
  }

  void _onStatus(String s) {
    if (!mounted) return;
    if (s == 'accepted' && _status != 'accepted') {
      setState(() => _status = 'accepted');
      _startTimer();
      // L'autre a décroché : on récupère sa réponse si elle est déjà arrivée
      if (widget.outgoing) _pullSignals();
    } else if (const {'declined', 'ended', 'missed', 'failed'}.contains(s)) {
      setState(() => _status = s);
      _close(delay: true);
    }
  }

  Future<void> _onSignal(Map<String, dynamic> r) async {
    final id = (r['id'] as num?)?.toInt();
    if (id == null || _seen.contains(id) || r['sender'] == myUidOrNull) return;
    // Pas encore décroché (pas de connexion) : on ne marque pas le message comme lu,
    // il sera relu au moment où on décroche (sinon l'offre est perdue et il n'y a pas de son)
    final pc = _pc;
    if (pc == null) return;
    _seen.add(id);
    final p = r['payload'] is Map ? Map<String, dynamic>.from(r['payload'] as Map) : <String, dynamic>{};
    try {
      switch (r['kind']) {
        case 'offer':
          if (_remoteSet) return;
          await pc.setRemoteDescription(RTCSessionDescription(p['sdp'] as String?, p['type'] as String?));
          _remoteSet = true;
          await _flushIce();
          final answer = await pc.createAnswer({});
          await pc.setLocalDescription(answer);
          await _send('answer', {'sdp': answer.sdp, 'type': answer.type});
        case 'answer':
          if (!_remoteSet) {
            await pc.setRemoteDescription(RTCSessionDescription(p['sdp'] as String?, p['type'] as String?));
            _remoteSet = true;
            await _flushIce();
          }
        case 'ice':
          final c = RTCIceCandidate(p['candidate'] as String?, p['sdpMid'] as String?, (p['sdpMLineIndex'] as num?)?.toInt());
          if (_remoteSet) {
            await pc.addCandidate(c);
          } else {
            _pendingIce.add(c);
          }
      }
    } catch (_) {}
  }

  Future<void> _flushIce() async {
    final pc = _pc;
    if (pc == null) return;
    for (final c in List<RTCIceCandidate>.from(_pendingIce)) {
      try {
        await pc.addCandidate(c);
      } catch (_) {}
    }
    _pendingIce.clear();
  }

  Future<void> _send(String kind, Map<String, dynamic> payload) async {
    try {
      await supabase.from('lena_call_signals').insert({'call_id': widget.callId, 'kind': kind, 'payload': payload});
    } catch (_) {}
  }

  // ---- Micro + connexion
  Future<bool> _prepare() async {
    try {
      _local = await navigator.mediaDevices.getUserMedia({'audio': true, 'video': false});
    } catch (_) {
      if (mounted) showMsg(context, tr('call_mic_denied'), error: true);
      return false;
    }
    final pc = await createPeerConnection(_iceServers);
    _pc = pc;
    for (final t in _local!.getAudioTracks()) {
      await pc.addTrack(t, _local!);
    }
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      _send('ice', {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex});
    };
    pc.onTrack = (e) {
      if (e.streams.isNotEmpty) {
        for (final tr in e.streams.first.getAudioTracks()) {
          tr.enabled = true;
        }
        _remote.srcObject = e.streams.first;
        if (mounted) setState(() {});
      }
    };
    pc.onConnectionState = (s) {
      if (mounted && _status == 'accepted') {
        if (s == RTCPeerConnectionState.RTCPeerConnectionStateDisconnected) {
          setState(() => _quality = 'reconnecting');
        } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && _quality == 'reconnecting') {
          setState(() => _quality = 'good');
        }
      }
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed && mounted && _status == 'accepted') {
        setState(() => _status = 'failed');
        supabase.rpc('call_set', params: {'p_call': widget.callId, 'p_status': 'failed'}).catchError((_) => null);
        _close(delay: true);
      }
    };
    return true;
  }

  Future<void> _startCaller() async {
    if (!await _prepare()) {
      _hangUp();
      return;
    }
    final offer = await _pc!.createOffer({'offerToReceiveAudio': true});
    await _pc!.setLocalDescription(offer);
    await _send('offer', {'sdp': offer.sdp, 'type': offer.type});
  }

  bool _accepting = false;

  Future<void> _accept() async {
    if (_accepting) return;
    _accepting = true;
    InAppNotifier.i.stopRinging();
    CallKit.end(widget.callId);
    if (!await _prepare()) {
      _decline();
      return;
    }
    try {
      await supabase.rpc('call_set', params: {'p_call': widget.callId, 'p_status': 'accepted'});
    } catch (_) {}
    if (mounted) setState(() => _status = 'accepted');
    _startTimer();
    await _pullSignals();
  }

  Future<void> _decline() async {
    InAppNotifier.i.stopRinging();
    try {
      await supabase.rpc('call_set', params: {'p_call': widget.callId, 'p_status': 'declined'});
    } catch (_) {}
    _close();
  }

  Future<void> _hangUp() async {
    try {
      await supabase.rpc('call_set', params: {'p_call': widget.callId, 'p_status': 'ended'});
    } catch (_) {}
    _close();
  }

  void _startTimer() {
    _timeout?.cancel();
    _since ??= DateTime.now();
    _stats ??= Timer.periodic(const Duration(seconds: 3), (_) => _checkQuality());
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // Qualité de la connexion : temps de réponse + sons perdus
  Future<void> _checkQuality() async {
    final pc = _pc;
    if (pc == null || !mounted || _status != 'accepted' || _quality == 'reconnecting') return;
    try {
      double? rtt;
      int lost = 0, recv = 0;
      for (final r in await pc.getStats()) {
        final v = r.values;
        if (r.type == 'candidate-pair' && (v['state'] == 'succeeded' || v['nominated'] == true || v['nominated'] == 'true')) {
          final x = double.tryParse('${v['currentRoundTripTime'] ?? ''}');
          if (x != null) rtt = x;
        } else if (r.type == 'inbound-rtp' && '${v['kind'] ?? v['mediaType'] ?? 'audio'}' == 'audio') {
          lost += int.tryParse('${v['packetsLost'] ?? 0}') ?? 0;
          recv += int.tryParse('${v['packetsReceived'] ?? 0}') ?? 0;
        }
      }
      final dl = lost - _lastLost, dr = recv - _lastRecv;
      _lastLost = lost;
      _lastRecv = recv;
      final lossPct = dl + dr > 0 ? dl * 100 / (dl + dr) : 0;
      final weak = (rtt != null && rtt > 0.6) || lossPct > 8 || (dr == 0 && recv > 0);
      final q = weak ? 'weak' : 'good';
      if (q != _quality && mounted) setState(() => _quality = q);
    } catch (_) {}
  }

  void _close({bool delay = false}) {
    if (_closing) return;
    _closing = true;
    InAppNotifier.i.stopRinging();
    Future.delayed(Duration(milliseconds: delay ? 1400 : 0), () {
      if (mounted && Navigator.canPop(context)) Navigator.pop(context);
    });
  }

  void _toggleMute() {
    _muted = !_muted;
    for (final t in _local?.getAudioTracks() ?? const <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
    setState(() {});
  }

  void _toggleSpeaker() {
    _speaker = !_speaker;
    try {
      Helper.setSpeakerphoneOn(_speaker);
    } catch (_) {}
    setState(() {});
  }

  String get _label {
    switch (_status) {
      case 'ringing':
        return tr(widget.outgoing ? 'call_ringing_out' : 'call_ringing_in');
      case 'accepted':
        final d = DateTime.now().difference(_since ?? DateTime.now());
        return '${d.inMinutes.toString().padLeft(2, '0')}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
      case 'declined':
        return tr('call_declined');
      case 'missed':
        return tr('call_no_answer');
      case 'failed':
        return tr('call_failed');
      default:
        return tr('call_ended');
    }
  }

  Widget _round(CallGlyph icon, Color bg, String label, VoidCallback? onTap, {bool on = false}) => Column(children: [
        SizedBox(
          width: 70,
          height: 70,
          child: Material(
            color: on ? Colors.white : bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Center(child: CallIcon(icon, size: 30, color: on ? _ink : Colors.white)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
      ]);

  @override
  Widget build(BuildContext context) {
    final ringingIn = !widget.outgoing && _status == 'ringing';
    final live = _status == 'ringing' || _status == 'accepted';
    return PopScope(
      canPop: !live,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
                begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF2F7BEA), _blue, _ink]),
          ),
          child: SafeArea(
            child: Column(children: [
              const SizedBox(height: 18),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.lock_rounded, size: 14, color: Colors.white70),
                const SizedBox(width: 6),
                Text(tr('call_free_badge'), style: const TextStyle(color: Colors.white70, fontWeight: FontWeight.w700)),
              ]),
              const Spacer(),
              Container(
                width: 120,
                height: 120,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _orange,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 4),
                ),
                child: Text(_name.trim().isEmpty ? '?' : _name.trim().characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 50, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Text(_name.isEmpty ? 'Lena' : _name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              ),
              const SizedBox(height: 6),
              Text(_label, style: const TextStyle(color: Colors.white70, fontSize: 17, fontWeight: FontWeight.w600)),
              if (_status == 'accepted') ...[
                const SizedBox(height: 10),
                _QualityPill(_quality),
              ],
              // Le son de l'autre (invisible)
              Opacity(opacity: 0.01, child: SizedBox(width: 8, height: 8, child: RTCVideoView(_remote))),
              const Spacer(),
              if (ringingIn)
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _round(CallGlyph.hangup, _red, tr('call_decline'), _decline),
                  _round(CallGlyph.call, _green, tr('call_accept'), _accept),
                ])
              else if (live)
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _round(_muted ? CallGlyph.micOff : CallGlyph.mic, Colors.white24, tr('call_mute'), _toggleMute,
                      on: _muted),
                  _round(CallGlyph.hangup, _red, tr('call_hangup'), _hangUp),
                  _round(CallGlyph.speaker, Colors.white24, tr('call_speaker'), _toggleSpeaker, on: _speaker),
                ])
              else
                _round(CallGlyph.close, Colors.white24, tr('close'), () => Navigator.maybePop(context)),
              const SizedBox(height: 40),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Pastille « Bonne connexion / Connexion faible / Reconnexion… »
class _QualityPill extends StatelessWidget {
  final String q;
  const _QualityPill(this.q);
  @override
  Widget build(BuildContext context) {
    final color = q == 'good' ? _green : _orange;
    final bars = q == 'good' ? 4 : (q == 'weak' ? 2 : 1);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
      child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        for (var i = 0; i < 4; i++)
          Container(
            width: 4,
            height: 6.0 + i * 3,
            margin: const EdgeInsets.only(right: 2),
            decoration: BoxDecoration(
                color: i < bars ? color : Colors.white30, borderRadius: BorderRadius.circular(2)),
          ),
        const SizedBox(width: 8),
        Text(tr(q == 'good' ? 'call_q_good' : (q == 'weak' ? 'call_q_weak' : 'call_q_reco')),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
      ]),
    );
  }
}
