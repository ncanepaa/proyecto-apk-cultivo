import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/data.dart';
import '../../core/preferences.dart';
import '../weather/weather_card.dart';
import 'photo_service.dart' show photoQualityIssue;
import 'offline_photo_queue.dart';
import 'guided_camera_page.dart';
import 'offline_genetics_catalog.dart';

const stages={'vegetation':'Vegetación','preflower':'Prefloración','flower':'Floración'};
const banks=[
  // Disponibles aun cuando el catálogo remoto no termine de cargar.
  'Anfibio Cultivares','Anfibio Semillas','BSF Seeds','Calyx Seeds',
  'Camalote Seeds','El Pampa Seeds','Green Lion Seeds',"Heaven's Fruit",
  'Kame Seeds','La Maga','Pot Corn','Riqui Genetics','Silver River Seeds',
  'Sweed Lab','Sur Genetics','Trikoma Sur','Vultur Genetics',
  'Advanced Seeds',"Barney's Farm",'Blimburn Seeds','Dutch Passion',
  'Fast Buds','Green House Seed Co.','Humboldt Seed Organization',
  'Kannabia','Night Owl Seeds','Pyramid Seeds','Royal Queen Seeds',
  'Seedstockers','Seedsman','Sensi Seeds','Sweet Seeds',
];
const brands=['Advanced Nutrients','Atami','Athena','Azteka Nutrients','BAC','Biobizz','Canna','Cannabiogen','Dutch Pro','Eco Mambo','General Hydroponics','Green House Feeding','Grotek','House & Garden','Kawsay','Mantra','Mills','Namasté Nutrientes','Pangea Nutrientes','Phitonat','Plagron','Powder Feeding','Pura Pacha','Top Crop','Treemix','Vamp'];
const lampTypes={'led':'LED espectro completo','quantum':'LED Quantum Board','cob':'LED COB','hps':'Sodio HPS','mh':'Halogenuros metálicos','cfl':'Fluorescente / CFL','other':'Otro'};
const wattages=[50,100,150,200,250,300,400,480,600,720,1000];

class Product {
  final String brand,name;
  final List<String> phases;
  final String? catalogId;
  const Product(this.brand,this.name,this.phases,[this.catalogId]);
  String get key => brand+'|'+name;
}
const sample=<Product>[
  Product('Advanced Nutrients','pH Perfect Sensi Grow A',['vegetation']),
  Product('Advanced Nutrients','pH Perfect Sensi Grow B',['vegetation']),
  Product('Advanced Nutrients','Iguana Juice Grow',['vegetation']),
  Product('Advanced Nutrients','Bud Ignitor',['preflower']),
  Product('Advanced Nutrients','pH Perfect Sensi Bloom A',['preflower','flower']),
  Product('Advanced Nutrients','pH Perfect Sensi Bloom B',['preflower','flower']),
  Product('Advanced Nutrients','Big Bud',['flower']),
  Product('Advanced Nutrients','Overdrive',['flower']),
  Product('Kawsay','Base A',['vegetation','preflower','flower']),
  Product('Kawsay','Base B',['vegetation','preflower','flower']),
  Product('Kawsay','Vege',['vegetation']),
  Product('Kawsay','Bloom',['preflower','flower']),
  Product('House & Garden','Grow Powder',['vegetation']),
  Product('House & Garden','Roots Excelurator Gold',['vegetation','preflower']),
  Product('House & Garden','Bloom Powder',['preflower','flower']),
  Product('House & Garden','Bud-XL',['flower']),
  Product('House & Garden','Top Booster',['flower']),
  Product('Namasté Nutrientes','Amazonia',['vegetation']),
  Product('Namasté Nutrientes','Oro Negro',['vegetation']),
  Product('Namasté Nutrientes','Trico+',['preflower','flower']),
  Product('Namasté Nutrientes','Flora Booster',['flower']),
  Product('Top Crop','Top Veg',['vegetation']),
  Product('Top Crop','Top Bloom',['preflower','flower']),
  Product('Top Crop','Top Candy',['flower']),
  Product('Biobizz','Bio-Grow',['vegetation']),
  Product('Biobizz','Bio-Bloom',['preflower','flower']),
  Product('Biobizz','Top-Max',['flower']),
];

class PlantFormPage extends ConsumerStatefulWidget {
  const PlantFormPage({super.key});
  @override
  ConsumerState<PlantFormPage> createState()=>_Wizard();
}

class _Wizard extends ConsumerState<PlantFormPage> {
  final name=TextEditingController(),variety=TextEditingController(),bank=TextEditingController();
  final brandFilter=TextEditingController(),productFilter=TextEditingController();
  DateTime? sprout;
  int step=0,phase=0,power=150,lightHours=18,sunHours=7;
  String environment='indoor',lamp='led',flowering='unknown',seed='unknown',duration='auto',mode='mixed';
  bool busy=false;
  bool showIdentityErrors=false;
  String? catalogWarning;
  Uint8List? firstPhotoBytes;
  double? firstHeight;
  final chosenBrands=<String>{},choices=<String>{};
  List<Product> approved=[];
  final copiedProducts=<Product>[];
  String? copiedFrom;
  final Map<String,List<String>> varietiesByBank={
    for(final e in offlineGeneticsByBank.entries)e.key:[...e.value],
  };
  List<String> savedBanks=[];
  final Map<String,String> bankOrigins={};
  final Set<String> pendingBanks={};
  final Set<String> pendingVarieties={};
  @override
  void initState(){super.initState();load();}
  Future<void> load()async{
    // La ausencia de una tabla opcional no debe bloquear las variedades.
    final uid=db.auth.currentUser?.id;
    if(uid==null)return;
    try{
      final p=await db.from('fertilizer_catalog')
        .select('id,brand,name,stages').eq('status','approved').limit(1000);
      if(mounted)setState(()=>approved=[
        for(final r in p)Product(r['brand'] as String,r['name'] as String,
          List<String>.from(r['stages'] as List),r['id'] as String),
      ]);
    }catch(_){ /* Mantener fertilizantes locales. */ }
    try{
      final g=await db.from('genetics_catalog')
        .select('bank,variety,status').or('status.eq.approved,submitted_by.eq.$uid').limit(2000);
      if(mounted)setState((){
        for(final r in g){
          final b=r['bank'] as String, v=r['variety'] as String;
          final key=varietiesByBank.keys.firstWhere(
            (k)=>k.toLowerCase()==b.toLowerCase(),orElse:()=>b);
          final values=varietiesByBank.putIfAbsent(key,()=>[]);
          if(!values.any((x)=>x.toLowerCase()==v.toLowerCase()))values.add(v);
          if(r['status']!='approved')pendingVarieties.add('${b.toLowerCase()}|${v.toLowerCase()}');
        }
        savedBanks={...savedBanks,...g.map((r)=>r['bank'] as String)}.toList()..sort();
      });
    }catch(_){
      if(mounted)setState(()=>catalogWarning='Mostrando variedades incluidas en la app. El catálogo en línea no está disponible.');
    }
    try{
      final rows=await db.from('seed_bank_catalog')
        .select('name,origin_country,status').or('status.eq.approved,submitted_by.eq.$uid').limit(2000);
      if(mounted)setState((){
        for(final r in rows){
          final b=r['name'] as String;
          bankOrigins[b]=r['origin_country']?.toString()??'Otro país';
          if(r['status']!='approved')pendingBanks.add(b.toLowerCase());
        }
        savedBanks={...savedBanks,...rows.map((r)=>r['name'] as String)}.toList()..sort();
      });
    }catch(_){
      if(mounted)setState(()=>catalogWarning='Mostrando bancos y variedades incluidos en la app. El catálogo en línea no está disponible.');
    }
  }
  List<Product> get products {
    final map=<String,Product>{for(final p in sample)p.key:p};
    for(final p in approved){map[p.key]=p;}
    for(final p in copiedProducts){
      final existing=map[p.key];
      map[p.key]=existing==null ? p : Product(p.brand,p.name,
        {...existing.phases,...p.phases}.toList(),existing.catalogId ?? p.catalogId);
    }
    return map.values.toList();
  }
  void tell(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Widget suggestion(String title,TextEditingController ctl,List<String> suggestions,{bool bankField=false}){
    final q=ctl.text.toLowerCase();
    final options=suggestions.toSet().where((s)=>q.isEmpty||s.toLowerCase().contains(q)).toList();
    if(bankField&&q.isEmpty){
      int rank(String name){
        switch(bankOrigins[name]){
          case 'Argentina':return 0;
          case 'Chile':return 1;
          case 'Uruguay':return 2;
          case 'Internacional':return 3;
          default:return 4;
        }
      }
      options.sort((a,b)=>rank(a)!=rank(b)?rank(a).compareTo(rank(b)):a.toLowerCase().compareTo(b.toLowerCase()));
    }
    final matches=options.take(7);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      TextField(controller:ctl,onChanged:(v){setState((){if(bankField)variety.clear();});},
        decoration:InputDecoration(labelText:title,border:const OutlineInputBorder(),
          errorText:showIdentityErrors&&ctl.text.trim().isEmpty?'Campo obligatorio':null)),
      SizedBox(height:46,child:ListView(scrollDirection:Axis.horizontal,children:[
        for(final item in matches)Padding(padding:const EdgeInsets.only(right:5),
          child:ActionChip(label:Text(bankField
            ?(pendingBanks.contains(item.toLowerCase())?'$item · Pendiente':'$item · ${bankOrigins[item]??'Catálogo'}')
            :(pendingVarieties.contains('${bank.text.trim().toLowerCase()}|${item.toLowerCase()}')?'$item · Pendiente':item)),
            onPressed:(){ctl.text=item;setState((){if(bankField)variety.clear();});})),
      ])),
    ]);
  }
  Widget identity()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Identificá tu planta',style:TextStyle(fontWeight:FontWeight.bold,fontSize:19)),
    const SizedBox(height:14),
    TextField(controller:name,onChanged:(_)=>setState((){}),decoration:InputDecoration(labelText:'Nombre de la planta *',border:const OutlineInputBorder(),errorText:showIdentityErrors&&name.text.trim().isEmpty?'Ingresá un nombre':null)),
    const SizedBox(height:14),
    suggestion('Banco de semillas *',bank,[...banks,...offlineGeneticsByBank.keys,...savedBanks],bankField:true),
    const SizedBox(height:8),
    suggestion('Genética / variedad *',variety,varietiesByBank.entries
      .where((entry)=>entry.key.toLowerCase()==bank.text.trim().toLowerCase())
      .expand((entry)=>entry.value).toList()),
    if(catalogWarning!=null)Padding(padding:const EdgeInsets.only(top:4,bottom:8),child:Text(catalogWarning!,style:const TextStyle(fontSize:12,color:Colors.orange))),
    if(showIdentityErrors)Padding(padding:const EdgeInsets.only(top:8,bottom:8),child:Text(identityError()??'',style:TextStyle(color:Theme.of(context).colorScheme.error,fontWeight:FontWeight.w600))),
    const Padding(padding:EdgeInsets.only(top:4,bottom:8),
      child:Text('Elegí un banco y después su variedad. Si no aparecen, podés escribirlos: se solicitará su incorporación a la biblioteca global. No se hacen búsquedas con IA.',style:TextStyle(fontSize:12))),
    ListTile(title:Text('Fecha de brote *',style:TextStyle(color:showIdentityErrors&&sprout==null?Theme.of(context).colorScheme.error:null)),
      subtitle:Text(sprout==null?'Seleccionar fecha':DateFormat('dd/MM/yyyy').format(sprout!)),
      trailing:const Icon(Icons.calendar_month),
      onTap:()async{
        final d=await showDatePicker(context:context,initialDate:sprout??DateTime.now(),firstDate:DateTime(2015),lastDate:DateTime.now());
        if(d!=null)setState(()=>sprout=d);
      }),
  ]);
  Widget dropdown(String label,String value,Map<String,String> values,ValueChanged<String> change)=>
    DropdownButtonFormField<String>(value:value,isExpanded:true,decoration:InputDecoration(labelText:label),
      items:[for(final e in values.entries)DropdownMenuItem(value:e.key,child:Text(e.value,overflow:TextOverflow.ellipsis))],
      onChanged:(v){if(v!=null)setState(()=>change(v));});
  Widget environmentPage()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Tipo y ambiente',style:TextStyle(fontWeight:FontWeight.bold,fontSize:19)),
    dropdown('Floración',flowering,{'unknown':'Por determinar','auto':'Autofloreciente','photo':'Fotoperiódica'},(v)=>flowering=v),
    dropdown('Tipo de semilla',seed,{'unknown':'Por determinar','feminized':'Feminizada','regular':'Regular'},(v)=>seed=v),
    dropdown('Duración estimada',duration,{'auto':'Según la genética','3':'3 meses','5':'5 meses','9':'9 meses'},(v)=>duration=v),
    const SizedBox(height:12),
    SegmentedButton<String>(segments:const [ButtonSegment(value:'indoor',label:Text('Interior')),
      ButtonSegment(value:'outdoor',label:Text('Exterior'))],selected:{environment},
      onSelectionChanged:(s)=>setState(()=>environment=s.first)),
    const SizedBox(height:12),
    if(environment=='indoor')...[
      dropdown('Tipo de foco',lamp,lampTypes,(v)=>lamp=v),
      DropdownButtonFormField<int>(value:power,decoration:const InputDecoration(labelText:'Potencia'),
        items:[for(final w in wattages)DropdownMenuItem(value:w,child:Text('$w W'))],
        onChanged:(v){if(v!=null)setState(()=>power=v);}),
      DropdownButtonFormField<int>(value:lightHours,decoration:const InputDecoration(labelText:'Horas de luz al día'),
        items:[for(final h in [12,14,16,18,20,22,24])DropdownMenuItem(value:h,child:Text('$h h luz / '+(24-h).toString()+' h oscuridad'))],
        onChanged:(v){if(v!=null)setState(()=>lightHours=v);}),
    ]else
      DropdownButtonFormField<int>(value:sunHours,decoration:const InputDecoration(labelText:'Horas aproximadas de sol directo'),
        items:[for(var h=0;h<=14;h++)DropdownMenuItem(value:h,child:Text('$h horas por día'))],
        onChanged:(v){if(v!=null)setState(()=>sunHours=v);}),
  ]);

  /// Copia únicamente los productos y su etapa; nunca copia dosis ni eventos reales.
  /// La selección continúa siendo editable antes de crear la nueva planta.
  Future<void> copyFertilizers() async {
    if(busy)return;
    final ws=ref.read(currentWorkspaceProvider).valueOrNull;
    if(ws==null || !canEdit(ws)){tell('No tenés permiso para copiar configuraciones.');return;}
    try {
      final sources=List<Json>.from(await db.from('plants')
        .select('id,name').eq('workspace_id',ws['id'])
        .isFilter('deleted_at',null).order('created_at',ascending:false).limit(100));
      if(!mounted)return;
      if(sources.isEmpty){tell('Todavía no hay plantas desde las que copiar.');return;}
      final selected=await showDialog<Json>(
        context:context,
        builder:(ctx)=>SimpleDialog(
          title:const Text('Copiar fertilizantes de otra planta'),
          children:[
            for(final p in sources)
              SimpleDialogOption(
                onPressed:()=>Navigator.of(ctx).pop(p),
                child:Text(p['name'] as String? ?? 'Planta'),
              ),
          ],
        ),
      );
      if(selected==null || !mounted)return;
      final rows=List<Json>.from(await db.from('plant_fertilizer_choices')
        .select('catalog_id,brand,product_name,stage')
        .eq('plant_id',selected['id']));
      if(!mounted)return;
      if(rows.isEmpty){tell('Esa planta no tiene fertilizantes configurados.');return;}
      if(choices.isNotEmpty){
        final replace=await showDialog<bool>(
          context:context,
          builder:(ctx)=>AlertDialog(
            title:const Text('¿Reemplazar la selección actual?'),
            content:const Text('Se copiarán los productos y etapas de la otra planta. Podrás modificar la selección antes de crearla.'),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
              FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Reemplazar')),
            ],
          ),
        );
        if(replace!=true || !mounted)return;
      }
      final nextChoices=<String>{};
      final nextProducts=<Product>[];
      final nextBrands=<String>{};
      for(final r in rows){
        final stage=r['stage'] as String?;
        final brand=r['brand'] as String?;
        final productName=r['product_name'] as String?;
        if(stage==null || !stages.containsKey(stage) ||
          brand==null || brand.isEmpty || productName==null || productName.isEmpty)continue;
        nextProducts.add(Product(brand,productName,[stage],r['catalog_id'] as String?));
        nextBrands.add(brand);
        nextChoices.add('$stage|$brand|$productName');
      }
      if(nextChoices.isEmpty){tell('No hay productos compatibles para copiar.');return;}
      setState((){
        copiedProducts..clear()..addAll(nextProducts);
        choices..clear()..addAll(nextChoices);
        chosenBrands..clear()..addAll(nextBrands);
        mode='mixed';
        copiedFrom=selected['name'] as String?;
      });
      tell('Configuración copiada. Revisá los productos antes de crear la planta.');
    }catch(e){tell('No se pudo copiar la configuración: '+friendlyError(e));}
  }

  Widget fertilizerPage(){
    final current=stages.keys.elementAt(phase);
    final filter=productFilter.text.toLowerCase();
    final available=products.where((p)=>chosenBrands.contains(p.brand)&&p.phases.contains(current)&&p.name.toLowerCase().contains(filter)).toList();
    final allBrands={...brands,...products.map((p)=>p.brand)};
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Elegí tus fertilizantes',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
      const SizedBox(height:8),
      OutlinedButton.icon(onPressed:busy?null:copyFertilizers,
        icon:const Icon(Icons.content_copy),label:const Text('Copiar de otra planta')),
      if(copiedFrom!=null)Padding(padding:const EdgeInsets.only(bottom:8),
        child:Text('Configuración de $copiedFrom. Podés agregar o quitar productos.',style:const TextStyle(fontSize:12))),
      dropdown('Modalidad',mode,{'mixed':'Productos de distintas marcas','same':'Productos de una marca','later':'Configurar más adelante'},(v){mode=v;if(v=='same'&&chosenBrands.length>1){final first=chosenBrands.first;chosenBrands..clear()..add(first);}}),
      if(mode!='later')...[
        TextField(controller:brandFilter,onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Buscar marca',prefixIcon:Icon(Icons.search))),
        SizedBox(height:120,child:ListView(children:[
          for(final b in allBrands.where((v)=>v.toLowerCase().contains(brandFilter.text.toLowerCase())))
            CheckboxListTile(dense:true,title:Text(b),value:chosenBrands.contains(b),
              onChanged:(v)=>setState((){
                if(v==true){if(mode=='same')chosenBrands.clear();chosenBrands.add(b);}
                else{chosenBrands.remove(b);}
              })),
        ])),
        const SizedBox(height:10),
        Wrap(spacing:5,children:[
          for(var i=0;i<3;i++)ChoiceChip(label:Text(stages.values.elementAt(i)),
            selected:phase==i,onSelected:(_)=>setState((){phase=i;productFilter.clear();})),
        ]),
        TextField(controller:productFilter,onChanged:(_)=>setState((){}),decoration:const InputDecoration(labelText:'Filtrar productos en esta etapa')),
        if(chosenBrands.isEmpty)const Text('Seleccioná una o varias marcas.')
        else if(available.isEmpty)const Text('No hay productos registrados para esta etapa.')
        else for(final b in chosenBrands)...[
          if(available.any((p)=>p.brand==b))Padding(padding:const EdgeInsets.only(top:12),
            child:Text(b,style:const TextStyle(fontWeight:FontWeight.bold))),
          for(final p in available.where((p)=>p.brand==b))
            CheckboxListTile(dense:true,title:Text(p.name),
              subtitle:Text(p.catalogId==null?'Clasificación inicial por revisar':'Ficha global aprobada'),
              value:choices.contains(current+'|'+p.key),
              onChanged:(v)=>setState((){
                final key=current+'|'+p.key;
                if(v==true){choices.add(key);}else{choices.remove(key);}
              })),
        ],
        Row(children:[
          if(phase>0)TextButton(onPressed:()=>setState(()=>phase--),child:const Text('Anterior etapa')),
          const Spacer(),
          if(phase<2)TextButton(onPressed:()=>setState(()=>phase++),child:const Text('Siguiente etapa')),
        ]),
        const Text('Las etapas iniciales son orientativas; las fichas globales requieren aprobación. No se asignan dosis.',style:TextStyle(fontSize:12)),
      ],
    ]);
  }
  Future<void> captureFirstPhoto()async {
    final imperial=ref.read(imperialUnitsProvider);
    try{
      final picked=await Navigator.push<XFile>(context,
        MaterialPageRoute(builder:(_)=>const GuidedCameraPage()));
      if(picked==null)return;
      final bytes=await FlutterImageCompress.compressWithFile(
        picked.path,minWidth:2560,minHeight:2560,quality:92,
        format:CompressFormat.jpeg);
      if(bytes==null){tell('No se pudo procesar la imagen. Reintentá.');return;}
      final issue=photoQualityIssue(bytes);
      if(issue!=null){tell(issue);return;}
      if(!mounted)return;
      final ctl=TextEditingController();
      final height=await showDialog<double>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('Altura inicial de la planta'),
        content:Column(mainAxisSize:MainAxisSize.min,children:[
          const Text('Medí desde la superficie del sustrato hasta la punta más alta.'),
          const SizedBox(height:12),
          TextField(controller:ctl,keyboardType:const TextInputType.numberWithOptions(decimal:true),
            decoration:InputDecoration(labelText:'Altura en ${imperial?'in':'cm'} *',border:const OutlineInputBorder())),
        ]),
        actions:[
          TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancelar')),
          FilledButton(onPressed:(){
            final n=double.tryParse(ctl.text.trim().replaceAll(',','.'));
            if(n==null||n<=0||storedCentimeters(n,imperial:imperial)>2000){ScaffoldMessenger.of(ctx).showSnackBar(
              SnackBar(content:Text('Ingresá una altura válida en ${imperial?'pulgadas':'centímetros'}.')));return;}
            Navigator.pop(ctx,storedCentimeters(n,imperial:imperial));
          },child:const Text('Confirmar')),
        ]));
      if(height==null||!mounted)return;
      setState((){firstPhotoBytes=bytes;firstHeight=height;});
    }catch(e){tell('No se pudo capturar la foto: ${friendlyError(e)}');}
  }
  Widget summary()=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Revisar y crear',style:TextStyle(fontSize:19,fontWeight:FontWeight.bold)),
    Text('Planta: '+name.text.trim()),Text('Genética: '+variety.text.trim()),Text('Banco: '+bank.text.trim()),
    Text('Brote: '+(sprout==null?'—':DateFormat('dd/MM/yyyy').format(sprout!))),
    Text(environment=='indoor'?'Interior · '+(lampTypes[lamp]??'')+' · $power W · $lightHours h':'Exterior · $sunHours h de sol directo'),
    const Divider(height:18),
    const Text('Primera fotografía obligatoria',style:TextStyle(fontWeight:FontWeight.bold)),
    const SizedBox(height:8),
    const Text('Sacá la foto desde arriba hacia abajo, con la planta completa, centrada y bien enfocada.'),
    const SizedBox(height:8),
    if(firstPhotoBytes!=null)...[
      GestureDetector(
        onTap:_showFirstPhotoFullScreen,
        child:ClipRRect(borderRadius:BorderRadius.circular(16),child:Container(
          height:280,width:double.infinity,color:Colors.black,
          child:Stack(fit:StackFit.expand,children:[
            Image.memory(firstPhotoBytes!,fit:BoxFit.contain),
            const Positioned(right:10,bottom:10,child:Icon(
              Icons.fullscreen_rounded,color:Colors.white,size:30)),
          ]),
        )),
      ),
      const Padding(padding:EdgeInsets.only(top:4),child:Text(
        'Tocá la foto para verla en pantalla completa.',
        style:TextStyle(fontSize:12,color:Colors.white70),
      )),
      Text('Altura registrada: ${formatHeight(firstHeight,imperial:ref.watch(imperialUnitsProvider))}'),
    ],
    OutlinedButton.icon(onPressed:busy?null:captureFirstPhoto,
      icon:const Icon(Icons.camera_alt),
      label:Text(firstPhotoBytes==null?'Tomar primera fotografía':'Repetir fotografía')),
    const Divider(height:18),
    const Text('Fertilizantes',style:TextStyle(fontWeight:FontWeight.bold)),
    if(mode=='later')const Text('Configurar más adelante'),
    if(mode!='later')for(final e in stages.entries)...[
      Text(e.value,style:const TextStyle(fontWeight:FontWeight.w600)),
      Text(choices.where((v)=>v.startsWith(e.key+'|')).map((v)=>v.substring(e.key.length+1).replaceAll('|',' — ')).join(', ')),
      const SizedBox(height:8),
    ],
  ]);
  void _showFirstPhotoFullScreen(){
    final bytes=firstPhotoBytes;
    if(bytes==null)return;
    Navigator.of(context).push<void>(MaterialPageRoute<void>(builder:(_)=>Scaffold(
      backgroundColor:Colors.black,
      appBar:AppBar(title:const Text('Foto de la planta'),
        backgroundColor:Colors.black,foregroundColor:Colors.white),
      body:InteractiveViewer(minScale:1,maxScale:4,
        child:SizedBox.expand(child:Image.memory(bytes,fit:BoxFit.contain))),
    )));
  }
  Future<void> save()async{
    if(busy)return;
    if(firstPhotoBytes==null || firstHeight==null){tell('La primera fotografía y altura son obligatorias.');return;}
    setState(()=>busy=true);
    try{
      final ws=ref.read(currentWorkspaceProvider).valueOrNull;
      if(ws==null||!canEdit(ws))throw StateError('Permisos insuficientes.');
      final loc=ref.read(defaultLocationProvider).valueOrNull;
      final row=await db.from('plants').insert({
        'workspace_id':ws['id'],'name':name.text.trim(),'variety':variety.text.trim(),
        'seed_bank':bank.text.trim(),'sprout_date':isoDay(sprout!),
        'environment':environment,'weather_location_id':loc?['id'],
        'created_by':db.auth.currentUser!.id,'flowering_type':flowering,
        'seed_category':seed,'cycle_months':int.tryParse(duration),
        'lighting_config':environment=='indoor'
          ?{'kind':lamp,'watts':power,'light_hours':lightHours}
          :{'direct_sun_hours':sunHours},
        'variety_info':null,
      }).select('id').single();
      // El registro local es la primera garantía de persistencia de la foto.
      // No dejamos una planta activa sin su primera imagen en la cola segura.
      try{
        await OfflinePhotoQueue.enqueue(plant:{...row,'workspace_id':ws['id']},
          bytes:firstPhotoBytes!,heightCm:firstHeight!);
        await OfflinePhotoQueue.syncPending();
      }catch(e){
        await db.from('plants').update({'deleted_at':DateTime.now().toUtc().toIso8601String()})
          .eq('id',row['id']);
        rethrow;
      }
      if(mode!='later'&&choices.isNotEmpty){
        final items=<Map<String,dynamic>>[];
        for(final choice in choices){
          final i=choice.indexOf('|');
          final stage=choice.substring(0,i);
          final key=choice.substring(i+1);
          final matches=products.where((p)=>p.key==key);
          if(matches.isEmpty)continue;
          final p=matches.first;
          items.add({'plant_id':row['id'],'catalog_id':p.catalogId,
            'brand':p.brand,'product_name':p.name,'stage':stage});
        }
        if(items.isNotEmpty)await db.from('plant_fertilizer_choices').insert(items);
      }
      // Las propuestas son globales, pero nunca se publican sin moderación.
      final bankName=bank.text.trim(), varietyName=variety.text.trim();
      final approvedBank=savedBanks.any((b)=>b.toLowerCase()==bankName.toLowerCase());
      if(!approvedBank){
        try{
          await db.from('seed_bank_catalog').insert({
            'name':bankName,'status':'pending','submitted_by':db.auth.currentUser!.id,
          });
        }catch(_){ /* Una propuesta de este banco puede existir ya. */ }
      }
      final approvedVariety=varietiesByBank.entries.any((e)=>
        e.key.toLowerCase()==bankName.toLowerCase() &&
        e.value.any((v)=>v.toLowerCase()==varietyName.toLowerCase()));
      if(!approvedVariety){
        try{
          await db.from('genetics_catalog').insert({
            'bank':bankName,'variety':varietyName,'status':'pending',
            'submitted_by':db.auth.currentUser!.id,
          });
        }catch(_){ /* Puede existir una propuesta pendiente del mismo banco/variedad. */ }
      }
      if(mounted)context.go('/plants');
    }catch(e){tell('No se pudo guardar: '+friendlyError(e));}
    finally{if(mounted)setState(()=>busy=false);}
  }
  String? identityError(){
    if(name.text.trim().isEmpty)return 'Ingresá el nombre de la planta.';
    if(bank.text.trim().isEmpty)return 'Elegí o escribí el banco de semillas.';
    if(variety.text.trim().isEmpty)return 'Elegí o escribí la genética / variedad.';
    if(sprout==null)return 'Falta seleccionar la fecha de brote (tocá el calendario).';
    return null;
  }
  void next(){
    FocusManager.instance.primaryFocus?.unfocus();
    if(step==0){
      final error=identityError();
      setState(()=>showIdentityErrors=error!=null);
      if(error!=null){tell(error);return;}
    }
    if(step<3)setState(()=>step++);
  }
  @override
  void dispose(){
    for(final c in [name,variety,bank,brandFilter,productFilter]){c.dispose();}
    super.dispose();
  }
  @override
  Widget build(BuildContext context){
    final pages=[identity(),environmentPage(),fertilizerPage(),summary()];
      return Scaffold(resizeToAvoidBottomInset:true,appBar:AppBar(title:const Text('Nueva planta')),
      body:ListView(padding:const EdgeInsets.fromLTRB(18,18,18,32),children:[
        Text('Paso '+(step+1).toString()+' de 4',style:const TextStyle(fontWeight:FontWeight.bold)),
        const SizedBox(height:8),
        LinearProgressIndicator(value:(step+1)/4),
        const SizedBox(height:18),
        pages[step],
      ]),
      // Los botones siempre deben permanecer visibles, incluso si el
      // teclado o las sugerencias de banco ocupan la altura de la pantalla.
      bottomNavigationBar:SafeArea(
        minimum:const EdgeInsets.fromLTRB(18,10,18,14),
        child:Row(children:[
          if(step>0)OutlinedButton(onPressed:busy?null:()=>setState(()=>step--),child:const Text('Atrás')),
          const Spacer(),
          if(step<3)SizedBox(
            height:52,
            child:FilledButton.icon(
              onPressed:busy?null:next,
              icon:const Icon(Icons.arrow_forward),
              label:const Text('Siguiente'),
              style:FilledButton.styleFrom(minimumSize:const Size(140,52)),
            ),
          )
          else Expanded(child:SizedBox(
            height:56,width:double.infinity,
            child:FilledButton.icon(
              onPressed:busy?null:save,
              icon:Icon(busy?Icons.hourglass_top_rounded:Icons.check_circle_outline_rounded),
              label:Text(busy?'Creando planta...':'Crear planta'),
            ),
          )),
        ]),
      ));
  }
}
