import 'dart:async';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sólo usa el mecanismo nativo del teléfono. Nunca guarda huellas ni rostros.
class DeviceLockSettings {
  static final changed=ValueNotifier<int>(0);
  static String _key(String userId)=>'cultivo_device_lock_$userId';
  static Future<bool> enabled(String userId)async=>
    (await SharedPreferences.getInstance()).getBool(_key(userId))??false;
  static Future<void> set(String userId,bool value)async{
    final pref=await SharedPreferences.getInstance();
    if(!await pref.setBool(_key(userId),value)){
      throw StateError('No se pudo guardar la preferencia de seguridad.');
    }
    changed.value++;
  }
  static Future<bool> authenticate()async{
    final auth=LocalAuthentication();
    if(!await auth.isDeviceSupported())return false;
    try{return await auth.authenticate(
      localizedReason:'Desbloqueá Cultivo Control para ver tus plantas',
      options:const AuthenticationOptions(
        biometricOnly:false,stickyAuth:true,useErrorDialogs:true,
      ));
    }catch(_){return false;}
  }
}
class DeviceLockGate extends StatefulWidget {
  final Widget child;
  const DeviceLockGate({super.key,required this.child});
  @override
  State<DeviceLockGate> createState()=>_DeviceLockGateState();
}
class _DeviceLockGateState extends State<DeviceLockGate> with WidgetsBindingObserver {
  bool locked=false,checking=false;
  StreamSubscription<AuthState>? authSubscription;
  @override
  void initState(){
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    DeviceLockSettings.changed.addListener(_reload);
    authSubscription=Supabase.instance.client.auth.onAuthStateChange.listen((_)=>_reload());
    WidgetsBinding.instance.addPostFrameCallback((_)=>_reload());
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state){
    if(state==AppLifecycleState.resumed)_reload();
  }
  Future<void> _reload()async{
    if(!mounted || checking)return;
    final uid=Supabase.instance.client.auth.currentUser?.id;
    if(uid==null){setState(()=>locked=false);return;}
    final enabled=await DeviceLockSettings.enabled(uid);
    if(!mounted)return;
    if(!enabled){setState(()=>locked=false);return;}
    setState(()=>locked=true);
    await _unlock();
  }
  Future<void> _unlock()async{
    if(checking)return;
    checking=true;
    final ok=await DeviceLockSettings.authenticate();
    if(mounted)setState(()=>locked=!ok);
    checking=false;
  }
  @override
  void dispose(){
    WidgetsBinding.instance.removeObserver(this);
    DeviceLockSettings.changed.removeListener(_reload);
    authSubscription?.cancel();
    super.dispose();
  }
  @override
  Widget build(BuildContext context)=>Stack(children:[
    widget.child,
    if(locked)Positioned.fill(child:Material(
      color:Theme.of(context).scaffoldBackgroundColor,
      child:Center(child:Padding(padding:const EdgeInsets.all(28),
        child:Column(mainAxisSize:MainAxisSize.min,children:[
          const Icon(Icons.fingerprint,size:70),
          const SizedBox(height:12),
          const Text('Cultivo Control protegido',style:TextStyle(fontSize:20,fontWeight:FontWeight.bold)),
          const SizedBox(height:8),
          const Text('Desbloqueá con huella, rostro o credencial del dispositivo.'),
          const SizedBox(height:20),
          FilledButton.icon(onPressed:checking?null:_unlock,
            icon:const Icon(Icons.lock_open),label:const Text('Desbloquear')),
        ]))))),
  ]);
}
