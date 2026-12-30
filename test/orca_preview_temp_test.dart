import 'dart:io';
import 'package:flutter/services.dart';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lottie/lottie.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skift_app/features/pulse/widgets/orca_shuffle.dart';
void main(){
 testWidgets('render orca',(tester)async{
    final images=<ui.Image>[];
    await tester.runAsync(()async{
      final icons=FontLoader('MaterialIcons');
      icons.addFont(Future.value(File('C:/src/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync().buffer.asByteData()));
      await icons.load();
      await AssetLottie(orcaDiveAsset).load();
      for(final name in ['mood_city_pop','mood_electronic','mood_lofi_tape','mood_late_night','listening_kitten','mood_manila_fm','radio_sunset','mood_slowed_reverb','vinyl_designs/vinyl_anime_sakura']){
        final codec=await ui.instantiateImageCodec(File('assets/illustrations/$name.webp').readAsBytesSync(),targetWidth:320);
        images.add((await codec.getNextFrame()).image);
        codec.dispose();
      }
    });
    tester.view.devicePixelRatio=1;
    tester.view.physicalSize=const Size(390,476);
    final key=GlobalKey();
    final playing=ValueNotifier<int>(-1);
    Widget tile(int i){
      final tile=ValueListenableBuilder<int>(valueListenable:playing,builder:(_,id,child)=>Stack(fit:StackFit.expand,children:[child!, if(id==i) Container(decoration:BoxDecoration(border:Border.all(color:const Color(0xffffe9c8),width:2),borderRadius:BorderRadius.circular(15)),alignment:Alignment.topLeft,padding:const EdgeInsets.all(7),child:const CircleAvatar(radius:12,backgroundColor:Color(0xffffe9c8),child:Icon(Icons.equalizer_rounded,size:17,color:Colors.black)))]),child:ClipRRect(borderRadius:BorderRadius.circular(15),child:RawImage(image:images[i],fit:BoxFit.cover)));
      return tile.orcaSong(i==7?'song':null,()=>playing.value=i);
    }
    await tester.pumpWidget(MaterialApp(home:RepaintBoundary(key:key,child:ColoredBox(color:const Color(0xff0b0a0e),child:OrcaHome(reduceMotion:false,child:Padding(padding:const EdgeInsets.symmetric(horizontal:18),child:Column(children:[
      const SizedBox(height:20),
      Row(children:[OrcaWordmark(child:SvgPicture.string(File('assets/brand/skift_header_white.svg').readAsStringSync(),width:70,height:24)),const Spacer(),const Icon(Icons.search_rounded,color:Colors.white,size:24),const SizedBox(width:18),const Icon(Icons.account_circle_rounded,color:Colors.white,size:26)]),
      const SizedBox(height:54),
      Expanded(child:GridView.count(physics:const NeverScrollableScrollPhysics(),crossAxisCount:3,mainAxisSpacing:8,crossAxisSpacing:8,children:List.generate(9,tile))),
    ])))))));
    await tester.pumpAndSettle();
    for(int i=0;i<114;i++){
      if(i==9 || i==14) await tester.tap(find.byType(OrcaWordmark));
      await tester.pump(const Duration(microseconds:16667));
      final b=key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      await tester.runAsync(()async{
        final img=await b.toImage(pixelRatio:2);
        final data=await img.toByteData(format:ui.ImageByteFormat.png);
        File('build/orca-frames/$i.png').writeAsBytesSync(data!.buffer.asUint8List());
        img.dispose();
      });
    }
    expect(playing.value,7);
    await tester.pumpWidget(const SizedBox());
    for(final image in images) { image.dispose(); }
  });
}

