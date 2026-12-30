// Run from the Flutter project with sharp and png-to-ico installed.
const fs = require('node:fs');
const sharp = require('sharp');
const res = 'android/app/src/main/res';
const ios = 'ios/Runner/Assets.xcassets';
const palettes = {
  original: ['#000000', '#FFE9C8'],
  snow: ['#FFFFFF', '#FFE9C8'],
  arctic: ['#001B40', '#BDEEFF'],
  amethyst: ['#480655', '#EEC9FF'],
  coral: ['#FF444C', '#FFE4CD'],
  matcha: ['#004F26', '#ADFFD3'],
};
// Orca traced in the 392-unit tile coordinates of the supplied sheet.
const back = 'M12 256 C26 193 78 153 94 129 C116 94 89 60 58 41 C34 26 105 5 175 74 C199 98 201 102 226 104 C325 111 373 177 380 230 C389 289 285 322 213 346 C171 360 141 391 110 392 L106 392 C143 382 181 343 205 300 C253 213 335 261 357 254 C396 245 356 125 227 116 C125 109 45 181 12 256Z';
const fin = 'M25 356 C24 329 77 282 111 271 C143 261 153 281 135 310 C121 334 92 381 111 385 L126 388 C91 399 47 384 25 356Z';
const eye = 'M183 224 C183 203 190 193 210 196 C231 199 277 213 277 222 C277 231 229 249 208 253 C189 256 183 245 183 224Z';
const mark = back + fin + eye;
const svg = (art, box = '0 0 392 392') =>
  '<svg xmlns="http://www.w3.org/2000/svg" viewBox="'+box+'" width="1024" height="1024">'+art+'</svg>';
const write = (p, text) => fs.writeFileSync(p, text+'\n');
async function render(name, [bg, ink]) {
  const primary = name === 'original';
  const key = primary ? 'ic_launcher' : 'ic_'+name;
  const snow = name === 'snow';
  const body = snow ? '<path fill="black" stroke="black" stroke-width="6" d="M12 256 Q88 105 227 112 Q370 125 380 237 L360 270 L110 392 L26 356 Q1 331 6 280Z"/>' : '';
  const art = body+'<path fill="'+ink+'" '+(snow?'stroke="black" stroke-width="3" stroke-linejoin="round" ':'')+'d="'+mark+'"/>';
  const png = (file, size, pad=0, transparent=false) => {
    const box = [-pad,-pad,392+2*pad,392+2*pad].join(' ');
    const source = svg((transparent?'':'<rect x="-200" y="-200" width="792" height="792" fill="'+bg+'"/>')+art, box);
    const image = sharp(Buffer.from(source)).resize(size);
    return (transparent?image:image.flatten()).png().toFile(file);
  };
  await png('assets/brand/ic_'+name+'.png',392);
  for(const [density,size] of Object.entries({mdpi:48,hdpi:72,xhdpi:96,xxhdpi:144,xxxhdpi:192})) {
    const base = res+'/mipmap-'+density+'/'+key;
    await png(base+'.png',size);
    await png(base+'_foreground.png',size*2.25,143,true);
  }
  write(res+'/drawable/'+key+'_background.xml','<shape xmlns:android="http://schemas.android.com/apk/res/android"><solid android:color="'+bg+'"/></shape>');
  write(res+'/mipmap-anydpi-v26/'+key+'.xml',`<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/${key}_background" />
    <foreground android:drawable="@mipmap/${key}_foreground" />
</adaptive-icon>`);
  if(!primary) {
    const dir = ios+'/'+name+'.appiconset/';
    fs.mkdirSync(dir,{recursive:true});
    await png(dir+name+'.png',1024);
    write(dir+'Contents.json',JSON.stringify({images:[{filename:name+'.png',idiom:'universal',platform:'ios',size:'1024x1024'}],info:{author:'xcode',version:1}},null,2));
    return;
  }
  const dir = ios+'/AppIcon.appiconset/';
  for(const file of fs.readdirSync(dir).filter(f=>f.endsWith('.png'))) {
    const [,size,scale] = file.match(/x([\d.]+)@(\d)x/);
    await png(dir+file,size*scale);
  }
  for(const size of [192,512]) {
    await png('web/icons/Icon-'+size+'.png',size);
    await png('web/icons/Icon-maskable-'+size+'.png',size,75);
  }
  await png('web/favicon.png',64);
  const ico = (await import(require('url').pathToFileURL(require.resolve('png-to-ico')))).default;
  fs.writeFileSync('windows/runner/resources/app_icon.ico',await ico('assets/brand/ic_original.png'));
  write('assets/brand/skift_logo_mark.svg',svg('<path fill="#FFE9C8" d="'+mark+'"/>'));
  write(res+'/drawable/ic_stat_skift.xml',`<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp" android:height="24dp"
    android:viewportWidth="392" android:viewportHeight="392">
    <path android:fillColor="#FFFFFFFF" android:pathData="${mark}" />
</vector>`);
}
Promise.all(Object.entries(palettes).map(([name,colors])=>render(name,colors)));
