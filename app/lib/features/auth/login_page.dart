import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/theme.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}
class _LoginPageState extends State<LoginPage> {
  bool _busy=false;
  String? _error;
  Future<void> _login() async {
    setState(() { _busy=true; _error=null; });
    try {
      await Supabase.instance.client.auth.signInWithOAuth(
        OAuthProvider.google, redirectTo:'cultivocontrol://login-callback',
      );
    } on AuthException catch(e) {
      if(mounted)setState(()=>_error=e.message);
    } catch (_) {
      if(mounted)setState(()=>_error='No se pudo iniciar sesión con Google.');
    } finally {
      if(mounted)setState(()=>_busy=false);
    }
  }
  @override
  Widget build(BuildContext context)=>Scaffold(body:SafeArea(child:Center(child:SingleChildScrollView(
    padding:const EdgeInsets.all(28),child:ConstrainedBox(
      constraints:const BoxConstraints(maxWidth:420),
      child:Column(children:[
        const Icon(Icons.eco_rounded,color:CC.emerald,size:78),
        const SizedBox(height:18),
        Text('Cultivo Control',style:Theme.of(context).textTheme.headlineMedium?.copyWith(fontWeight:FontWeight.w800)),
        const SizedBox(height:10),
        const Text('Tus plantas, con memoria e inteligencia',textAlign:TextAlign.center),
        const SizedBox(height:32),
        if(_error!=null)Padding(padding:const EdgeInsets.only(bottom:16),child:Text(_error!,textAlign:TextAlign.center)),
        FilledButton.icon(onPressed:_busy?null:_login,
          icon:const Icon(Icons.login),
          label:Text(_busy?'Abriendo Google...':'Continuar con Google')),
        const SizedBox(height:12),
        const Text('Tus registros son privados y están asociados a tu cuenta de Google.',
          textAlign:TextAlign.center,style:TextStyle(fontSize:12)),
      ]),
    ),
  ))));
}
