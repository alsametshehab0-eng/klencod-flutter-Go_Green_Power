import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rive/rive.dart' as rive;

/// Uses a licensed .riv asset when supplied by the deployment package; graceful fallback otherwise.
class RiveStatus extends StatelessWidget {
  const RiveStatus({super.key,required this.asset,required this.fallback, this.height=120});
  final String asset; final Widget fallback; final double height;
  Future<bool> _exists() async { try { await rootBundle.load(asset); return true; } catch (_) { return false; } }
  @override Widget build(BuildContext context)=>SizedBox(height:height,child:FutureBuilder<bool>(future:_exists(),builder:(context,snapshot)=>snapshot.data==true?rive.RiveAnimation.asset(asset,fit:BoxFit.contain):fallback));
}
