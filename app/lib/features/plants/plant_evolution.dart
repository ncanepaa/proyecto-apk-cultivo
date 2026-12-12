import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../../core/data.dart';
import '../../core/preferences.dart';

/// Vista de evolución basada exclusivamente en fotografías y alturas registradas.
class PlantEvolution extends ConsumerStatefulWidget {
  final List<Json> photos;
  const PlantEvolution({super.key,required this.photos});
  @override
  ConsumerState<PlantEvolution> createState()=>_PlantEvolutionState();
}
class _PlantEvolutionState extends ConsumerState<PlantEvolution> {
  int beforeIndex=0,afterIndex=1;
  double reveal=.5;
  @override
  Widget build(BuildContext context) {
    final photos=widget.photos;
    final imperial=ref.watch(imperialUnitsProvider);
    final sorted=[...photos]..sort((a,b)=>
      (a['taken_at'] as String).compareTo(b['taken_at'] as String));
    final heights=sorted.where((p)=>p['height_cm']!=null).toList();
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Evolución de altura (${imperial?'in':'cm'})',style:Theme.of(context).textTheme.titleMedium),
      const SizedBox(height:8),
      if(heights.length<2)
        const Text('Necesitás al menos dos mediciones para ver el gráfico.')
      else SizedBox(height:190,child:LineChart(LineChartData(
        minY:0,
        lineBarsData:[LineChartBarData(
          isCurved:false,
          barWidth:2,
          dotData:const FlDotData(show:true),
          spots:[for(var i=0;i<heights.length;i++)
            FlSpot(i.toDouble(),(imperial
              ? (num.tryParse('${heights[i]['height_cm']}')??0)/2.54
              : (num.tryParse('${heights[i]['height_cm']}')??0)).toDouble())],
        )],
        titlesData:FlTitlesData(
          topTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),
          rightTitles:const AxisTitles(sideTitles:SideTitles(showTitles:false)),
          bottomTitles:AxisTitles(sideTitles:SideTitles(
            showTitles:true,
            getTitlesWidget:(value,meta){
              final i=value.toInt();
              if(i<0||i>=heights.length||value!=i.toDouble())return const SizedBox();
              final d=DateTime.tryParse(heights[i]['taken_at'].toString());
              return Text(d==null?'':('${d.day}/${d.month}'),style:const TextStyle(fontSize:9));
            },
          )),
        ),
      ))),
      const SizedBox(height:18),
      Text('Comparar fotografías',style:Theme.of(context).textTheme.titleMedium),
      const SizedBox(height:8),
      if(sorted.length<2)
        const Text('Registrá al menos dos fotografías para utilizar el comparador.')
      else ...[
        Row(children:[
          Expanded(child:DropdownButtonFormField<int>(
            value:beforeIndex<sorted.length?beforeIndex:0,
            decoration:const InputDecoration(labelText:'Antes'),
            items:[for(var i=0;i<sorted.length;i++) DropdownMenuItem(
              value:i,child:Text(_date(sorted[i]),overflow:TextOverflow.ellipsis))],
            onChanged:(v)=>setState(()=>beforeIndex=v??0),
          )),
          const SizedBox(width:12),
          Expanded(child:DropdownButtonFormField<int>(
            value:afterIndex<sorted.length?afterIndex:sorted.length-1,
            decoration:const InputDecoration(labelText:'Después'),
            items:[for(var i=0;i<sorted.length;i++) DropdownMenuItem(
              value:i,child:Text(_date(sorted[i]),overflow:TextOverflow.ellipsis))],
            onChanged:(v)=>setState(()=>afterIndex=v??1),
          )),
        ]),
        const SizedBox(height:12),
        _Comparison(before:sorted[beforeIndex<sorted.length?beforeIndex:0],
          after:sorted[afterIndex<sorted.length?afterIndex:sorted.length-1],
          reveal:reveal),
        Slider(value:reveal,onChanged:(v)=>setState(()=>reveal=v)),
        const Text('Deslizá para comparar. Las fotografías no se modifican.',
          style:TextStyle(fontSize:12)),
      ],
    ]);
  }
  String _date(Json p){
    final date=DateTime.tryParse(p['taken_at'].toString())?.toLocal();
    return date==null?'Sin fecha':'${date.day}/${date.month}/${date.year}';
  }
}
class _Comparison extends ConsumerWidget {
  final Json before,after;
  final double reveal;
  const _Comparison({required this.before,required this.after,required this.reveal});
  @override
  Widget build(BuildContext context,WidgetRef ref){
    final beforeUrl=ref.watch(signedUrlProvider(before['storage_path'] as String)).valueOrNull;
    final afterUrl=ref.watch(signedUrlProvider(after['storage_path'] as String)).valueOrNull;
    if(beforeUrl==null||afterUrl==null)return const SizedBox(height:200,child:Center(child:CircularProgressIndicator()));
    return AspectRatio(aspectRatio:1,child:LayoutBuilder(builder:(context,c){
      final size=c.maxWidth;
      return Stack(children:[
        Positioned.fill(child:Image.network(afterUrl,fit:BoxFit.cover)),
        Positioned(left:0,top:0,bottom:0,width:size*reveal,
          child:ClipRect(child:Align(alignment:Alignment.centerLeft,
            widthFactor:reveal,
            child:SizedBox(width:size,height:size,
              child:Image.network(beforeUrl,fit:BoxFit.cover))))),
        Positioned(left:size*reveal-1,top:0,bottom:0,child:Container(width:2,color:Colors.white)),
        Positioned(left:8,top:8,child:_tag('Antes')),
        Positioned(right:8,top:8,child:_tag('Después')),
      ]);
    }));
  }
  Widget _tag(String s)=>Container(padding:const EdgeInsets.symmetric(horizontal:8,vertical:4),
    decoration:BoxDecoration(color:Colors.black54,borderRadius:BorderRadius.circular(6)),
    child:Text(s,style:const TextStyle(color:Colors.white,fontSize:12)));
}
