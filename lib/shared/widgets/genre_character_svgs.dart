/// Embedded SVG strings for all 10 genre character illustrations from
/// ssets/illustrations/genre_characters/, enabling zero-latency
/// first-frame rendering and instant Hot Restart support.
class GenreCharacterSvgs {
  const GenreCharacterSvgs._();

  static String forId(String id) => _byId[id] ?? _byId['edm']!;

  static const Map<String, String> _byId = <String, String>{
    'blues_bass': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g6_skin" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFC2E2"/>
      <stop offset="65%" stop-color="#FF7DB8"/>
      <stop offset="100%" stop-color="#E54D95"/>
    </linearGradient>
    <linearGradient id="g6_pants" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3B5BFF"/>
      <stop offset="100%" stop-color="#1724A8"/>
    </linearGradient>
    <linearGradient id="g6_bass" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE47A"/>
      <stop offset="60%" stop-color="#FFB703"/>
      <stop offset="100%" stop-color="#E07A00"/>
    </linearGradient>
    <linearGradient id="g6_hair" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF6B35"/>
      <stop offset="100%" stop-color="#D62828"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="144" cy="436" rx="42" ry="10" fill="#0C0E14"/>
  <ellipse cx="294" cy="442" rx="36" ry="10" fill="#0C0E14"/>

  <!-- Wide fluffy orange curly hair cloud -->
  <g fill="url(#g6_hair)">
    <circle cx="232" cy="144" r="24"/>
    <circle cx="256" cy="160" r="22"/>
    <circle cx="244" cy="182" r="18"/>
    <circle cx="212" cy="136" r="16"/>
  </g>

  <!-- Left leg in wide royal-blue flared pants with gentle groove knee bend -->
  <path d="M180 282 C164 316, 154 352, 130 416 L180 418 C196 372, 206 332, 222 288 Z" fill="#1724A8"/>
  <path d="M106 422 C120 406, 156 406, 174 420 C180 428, 174 438, 150 438 L106 436 C98 432, 100 426, 106 422 Z" fill="#FFFFFF"/>
  <path d="M104 432 L174 434 M130 414 L138 424 M142 414 L148 424" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>

  <!-- Right wide flared royal-blue pant leg striding dynamically right -->
  <path d="M214 274 C256 306, 286 354, 306 416 L254 426 C236 372, 212 330, 186 296 Z" fill="url(#g6_pants)"/>
  <path d="M262 426 C276 410, 308 410, 322 426 C328 434, 320 446, 296 446 L262 442 C254 436, 256 430, 262 426 Z" fill="#FFFFFF"/>
  <path d="M260 438 L320 440 M282 418 L290 428 M294 418 L300 428" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>

  <!-- Pink torso leaning warmly into the bass -->
  <path d="M186 184 C208 166, 248 176, 258 208 C266 236, 254 274, 228 290 C200 298, 174 286, 168 258 C162 232, 172 198, 186 184 Z" fill="url(#g6_skin)"/>
  <path d="M170 258 C196 268, 230 266, 252 252 L244 274 C222 288, 192 290, 172 276 Z" fill="#1724A8"/>

  <!-- Tiny expressive face nestled in curly hair -->
  <circle cx="212" cy="154" r="15.5" fill="#FFC2E2"/>
  <path d="M202 152 C205 155, 209 155, 212 152" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
  <path d="M204 161 C208 164, 212 163, 215 160" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>

  <!-- Sweeping upper pink arm reaching up to bass neck -->
  <path d="M192 184 C160 174, 146 146, 158 122 C166 106, 186 110, 190 126 C192 144, 196 164, 206 180 Z" fill="url(#g6_skin)"/>

  <!-- Upright Golden Double Bass -->
  <g transform="translate(184,274) rotate(-8)">
    <line x1="0" y1="108" x2="0" y2="152" stroke="#0C0E14" stroke-width="4.5" stroke-linecap="round"/>
    <rect x="-7" y="-176" width="14" height="114" rx="5" fill="#0C0E14"/>
    <circle cx="0" cy="-182" r="11" fill="#0C0E14"/>
    <circle cx="-12" cy="-164" r="4" fill="#FFB703"/>
    <circle cx="12" cy="-156" r="4" fill="#FFB703"/>
    <path d="M0 -74 C36 -74, 52 -48, 42 -18 C36 -4, 24 2, 38 18 C58 44, 58 92, 32 108 C16 116, -16 116, -32 108 C-58 92, -58 44, -38 18 C-24 2, -36 -4, -42 -18 C-52 -48, -36 -74, 0 -74 Z" fill="url(#g6_bass)"/>
    <path d="M24 -68 C48 -52, 46 -22, 34 -4 C46 18, 56 64, 34 98 C22 108, 6 112, -4 112 C22 102, 34 66, 22 22 C14 4, 26 -14, 24 -68 Z" fill="#C96400" opacity="0.35"/>
    <path d="M-24 26 C-28 40, -18 52, -22 64 M24 26 C28 40, 18 52, 22 64" fill="none" stroke="#0C0E14" stroke-width="3.8" stroke-linecap="round"/>
    <rect x="-16" y="34" width="32" height="6" rx="3" fill="#FFF3D6"/>
    <path d="M-9 58 L9 58 L5 102 L-5 102 Z" fill="#0C0E14"/>
    <line x1="-4" y1="-170" x2="-4" y2="60" stroke="#FFFFFF" stroke-width="1.3" opacity="0.85"/>
    <line x1="0" y1="-170" x2="0" y2="60" stroke="#FFFFFF" stroke-width="1.3" opacity="0.85"/>
    <line x1="4" y1="-170" x2="4" y2="60" stroke="#FFFFFF" stroke-width="1.3" opacity="0.85"/>
  </g>

  <!-- Foreground sculpted pink arm swooping gracefully to pluck strings -->
  <path d="M244 196 C278 224, 268 276, 224 292 C200 300, 174 294, 168 278 C164 266, 180 256, 200 258 C224 260, 234 238, 222 216 Z" fill="url(#g6_skin)"/>
  <path d="M174 274 L190 272 M176 284 L192 282" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
  <ellipse cx="164" cy="132" rx="13" ry="10" transform="rotate(-18 164 132)" fill="#FFC2E2"/>
</svg>
''',
    'blues_sax': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g7_suit" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3E5BFF"/>
      <stop offset="65%" stop-color="#2032D4"/>
      <stop offset="100%" stop-color="#111A82"/>
    </linearGradient>
    <linearGradient id="g7_suit_hi" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#7088FF"/>
      <stop offset="100%" stop-color="#2B42EB"/>
    </linearGradient>
    <linearGradient id="g7_sax" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE873"/>
      <stop offset="55%" stop-color="#FFBE0B"/>
      <stop offset="100%" stop-color="#2AF598"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="136" cy="436" rx="46" ry="12" fill="#0C0E14"/>
  <ellipse cx="294" cy="368" rx="28" ry="8" fill="#0C0E14"/>

  <!-- Back groovy kicking right leg -->
  <path d="M222 254 C264 248, 304 268, 306 314 C308 332, 300 348, 290 356 L262 346 C268 320, 258 296, 224 286 Z" fill="#111A82"/>
  <path d="M262 344 C276 336, 304 340, 316 354 C320 362, 310 372, 292 372 L258 366 C252 358, 254 350, 262 344 Z" fill="#FFFFFF"/>
  <path d="M258 362 L314 364 M276 346 L284 356" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>

  <!-- Sweeping oversized blue bell-bottom front leg -->
  <path d="M204 252 C164 268, 134 300, 126 348 C122 368, 128 386, 146 392 L202 384 C202 350, 218 318, 246 286 C254 270, 232 246, 204 252 Z" fill="url(#g7_suit)"/>
  <path d="M196 268 C168 288, 148 320, 142 358 C154 366, 174 366, 188 358 C192 324, 208 294, 228 274 Z" fill="url(#g7_suit_hi)" opacity="0.5"/>

  <!-- MASSIVE FORESHORTENED FOREGROUND WHITE CHUNKY BOOT -->
  <g transform="translate(148,402) rotate(10)">
    <path d="M-24 -38 C-8 -46, 18 -44, 26 -24 C34 -4, 38 18, 26 32 C12 44, -22 44, -36 30 C-48 16, -40 -24, -24 -38 Z" fill="#FFFFFF"/>
    <path d="M-38 24 C-22 38, 12 38, 28 26 C32 34, 16 44, -8 44 C-28 44, -44 34, -38 24 Z" fill="#0C0E14"/>
    <path d="M-12 -16 L12 -14 M-14 -4 L14 -2 M-14 8 L14 10" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>
  </g>

  <!-- Sculptural arched jazz jacket torso (sleek curved hunch, NOT a sphere!) -->
  <path d="M108 206 C110 156, 164 126, 224 134 C258 138, 276 164, 266 196 C256 226, 246 254, 226 270 C194 278, 176 260, 172 232 C148 246, 114 236, 108 206 Z" fill="url(#g7_suit)"/>
  <!-- Broad curved shoulder-to-elbow highlight ridge -->
  <path d="M118 204 C126 162, 172 138, 220 144 C194 162, 166 178, 146 212 C134 218, 122 214, 118 204 Z" fill="url(#g7_suit_hi)" opacity="0.65"/>

  <!-- Tiny dark soulful head leaned into mouthpiece -->
  <circle cx="242" cy="140" r="15" fill="#0C0E14"/>
  <path d="M242 128 C252 128, 258 136, 256 146 C254 152, 246 156, 240 154 Z" fill="#FFB703"/>
  <path d="M248 138 L254 138" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>

  <!-- Gleaming Golden-to-Mint Saxophone cradled prominently -->
  <g transform="translate(216,208) rotate(24)">
    <path d="M8 -68 C20 -74, 34 -68, 38 -56" fill="none" stroke="#0C0E14" stroke-width="6" stroke-linecap="round"/>
    <path d="M10 -64 L-10 26 C-16 52, 4 72, 28 66 C48 60, 56 38, 50 16 L66 4 L26 -4 L26 24 C26 34, 18 40, 10 36 C4 32, 6 20, 10 4 L26 -60 Z" fill="url(#g7_sax)"/>
    <ellipse cx="46" cy="0" rx="20" ry="8.5" transform="rotate(-14 46 0)" fill="#111A82"/>
    <circle cx="8" cy="-32" r="4" fill="#FFFFFF"/>
    <circle cx="4" cy="-16" r="4" fill="#FFFFFF"/>
    <circle cx="0" cy="0" r="4" fill="#FFFFFF"/>
    <circle cx="-2" cy="16" r="4" fill="#FFFFFF"/>
  </g>

  <!-- Sculptural sweeping blue arms & expressive pink hands cradling sax -->
  <path d="M114 202 C110 236, 146 258, 192 248 L188 220 C160 222, 148 210, 152 192 Z" fill="#2032D4"/>
  <path d="M180 222 C194 218, 208 224, 206 236 C204 246, 190 248, 178 242 Z" fill="#FF92C2"/>
  <path d="M254 166 C272 184, 266 206, 236 206 L232 188 C244 186, 248 178, 240 170 Z" fill="#3E5BFF"/>
  <path d="M218 190 C230 184, 242 188, 242 198 C242 206, 228 208, 218 202 Z" fill="#FF92C2"/>
</svg>
''',
    'brazilian_funk': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g9_skin" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE473"/>
      <stop offset="65%" stop-color="#FFB703"/>
      <stop offset="100%" stop-color="#F48C06"/>
    </linearGradient>
    <linearGradient id="g9_vest" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3B5BFF"/>
      <stop offset="100%" stop-color="#192BC2"/>
    </linearGradient>
    <linearGradient id="g9_shorts" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#2AF598"/>
      <stop offset="65%" stop-color="#00C896"/>
      <stop offset="100%" stop-color="#008F7A"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="144" cy="404" rx="30" ry="8" fill="#0C0E14"/>
  <ellipse cx="288" cy="442" rx="48" ry="11" fill="#0C0E14"/>

  <!-- Back athletic leg stepping left -->
  <path d="M170 318 L146 374 L166 382 L194 328 Z" fill="#0C0E14"/>
  <g transform="translate(144,386) rotate(22)">
    <path d="M-24 -8 C-8 -16, 18 -14, 30 0 C36 8, 28 18, 12 18 L-26 14 Z" fill="#FFFFFF"/>
    <path d="M-24 10 L28 12" stroke="#00C896" stroke-width="4.5" stroke-linecap="round"/>
    <path d="M-4 -8 L2 4 M8 -6 L14 5" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>
  </g>

  <!-- Front dark athletic calf stepping wide right -->
  <path d="M236 334 L264 402 L292 392 L264 322 Z" fill="#0C0E14"/>
  <!-- Front oversized white & mint chunky sneaker -->
  <path d="M254 404 C272 388, 310 392, 328 414 C338 426, 330 440, 306 442 L252 436 C244 426, 246 412, 254 404 Z" fill="#FFFFFF"/>
  <path d="M248 430 C272 436, 308 438, 328 428" fill="none" stroke="#00C896" stroke-width="5.5" stroke-linecap="round"/>
  <path d="M276 404 L288 418 M290 406 L300 420" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>

  <!-- Wide mint-green patterned athletic funk shorts -->
  <path d="M170 222 C194 214, 232 222, 248 246 C272 280, 288 318, 290 346 L232 360 C222 332, 210 308, 198 294 C188 318, 178 342, 172 362 L134 344 C144 302, 156 260, 170 222 Z" fill="url(#g9_shorts)"/>
  <!-- Playful organic street pattern blobs on shorts -->
  <path d="M222 260 C240 256, 254 270, 248 286 C240 298, 216 292, 214 276 Z" fill="#9BF6FF" opacity="0.55"/>
  <path d="M246 306 C262 302, 276 316, 268 330 C258 340, 240 334, 240 320 Z" fill="#C8B6FF" opacity="0.65"/>
  <circle cx="164" cy="304" r="14" fill="#9BF6FF" opacity="0.45"/>

  <!-- Tilted energetic street-bounce cobalt jersey vest -->
  <path d="M140 142 C164 118, 212 120, 230 148 C242 172, 238 208, 224 232 L166 230 C150 206, 134 168, 140 142 Z" fill="url(#g9_vest)"/>
  <path d="M162 138 C172 166, 178 194, 178 226" fill="none" stroke="#FFE473" stroke-width="5" stroke-linecap="round"/>

  <!-- HUGE sweeping left golden arm bouncing dynamically down -->
  <path d="M144 144 C108 160, 94 200, 112 242 C122 266, 138 280, 154 282 L166 254 C150 246, 140 228, 140 206 C140 186, 152 170, 164 160 Z" fill="url(#g9_skin)"/>
  <!-- Fiery coral wrist sweatband -->
  <path d="M126 254 L158 242 L164 256 L132 268 Z" fill="#FF4733"/>
  <!-- Sculpted rhythmic open hand -->
  <path d="M138 268 C132 284, 142 302, 156 300 C168 298, 176 282, 168 266 Z" fill="#FFE473"/>
  <path d="M146 280 L148 296 M156 278 L158 294" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>

  <!-- Right sweeping golden arm bent sharply across chest -->
  <path d="M210 132 C246 140, 270 172, 260 204 C250 228, 214 234, 184 220 L192 196 C214 204, 230 202, 234 188 C236 176, 222 162, 204 154 Z" fill="url(#g9_skin)"/>
  <!-- Sculpted hand gesturing -->
  <path d="M172 204 C174 192, 192 190, 200 202 C204 212, 192 224, 178 220 Z" fill="#FFE473"/>
  <path d="M176 206 L190 206 M178 214 L190 214" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>

  <!-- Tiny tilted stylish head with dark shades -->
  <g transform="translate(184,112) rotate(-10)">
    <circle cx="0" cy="0" r="16" fill="#FFE473"/>
    <path d="M-16 -4 C-12 -18, 14 -18, 18 -4 C8 -8, -6 -8, -16 -4 Z" fill="#0C0E14"/>
    <rect x="-8" y="-3" width="22" height="7" rx="3.5" fill="#0C0E14"/>
    <path d="M-2 9 C2 12, 8 12, 11 8" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
  </g>
</svg>
''',
    'classical': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g4_suit" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF3B30"/>
      <stop offset="65%" stop-color="#D61F26"/>
      <stop offset="100%" stop-color="#960E15"/>
    </linearGradient>
    <linearGradient id="g4_violin" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#34F59E"/>
      <stop offset="100%" stop-color="#059669"/>
    </linearGradient>
    <linearGradient id="g4_boot" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE473"/>
      <stop offset="100%" stop-color="#F29F05"/>
    </linearGradient>
  </defs>

  <!-- Bold elongated curved black ground shadow -->
  <path d="M188 434 C224 418, 276 412, 304 424 C316 430, 304 446, 266 452 C226 458, 174 444, 188 434 Z" fill="#0C0E14"/>

  <!-- Floating soft musical petals/notes -->
  <path d="M168 120 C174 110, 182 112, 178 122 C174 128, 164 126, 168 120 Z" fill="#FF7DB8"/>
  <path d="M196 96 C202 86, 212 90, 206 100 C202 106, 192 104, 196 96 Z" fill="#FFE473"/>
  <circle cx="144" cy="142" r="4.5" fill="#FF7DB8"/>
  <circle cx="222" cy="110" r="3.8" fill="#34F59E"/>

  <!-- Back striding long slender crimson trouser -->
  <path d="M198 256 C186 296, 174 338, 166 376 L192 380 C204 342, 218 302, 230 262 Z" fill="#A6141B"/>
  <!-- Back chunky mustard boot -->
  <path d="M150 378 C162 364, 186 364, 196 382 C200 392, 188 402, 168 402 L144 398 C138 392, 142 384, 150 378 Z" fill="url(#g4_boot)"/>
  <path d="M144 394 L194 396" stroke="#0C0E14" stroke-width="5" stroke-linecap="round"/>

  <!-- Front sweeping grand-stride crimson trouser -->
  <path d="M214 250 C246 286, 270 338, 286 392 L252 402 C238 352, 218 308, 190 274 Z" fill="url(#g4_suit)"/>

  <!-- Front dramatic oversized mustard-yellow boot -->
  <path d="M244 394 C264 376, 296 364, 316 374 C328 380, 322 404, 298 422 C278 438, 250 434, 240 420 C236 412, 238 400, 244 394 Z" fill="url(#g4_boot)"/>
  <path d="M242 422 C264 434, 294 428, 316 402 L322 412 C298 438, 266 444, 240 430 Z" fill="#0C0E14"/>

  <!-- Sweeping red maestro suit torso & flowing coat-tail -->
  <path d="M190 156 C214 140, 254 146, 264 176 C272 206, 258 248, 234 270 C210 278, 184 268, 178 242 C172 216, 176 174, 190 156 Z" fill="url(#g4_suit)"/>
  <path d="M238 192 C266 212, 282 248, 290 286 C264 282, 244 266, 228 240 Z" fill="#B5171F"/>
  <!-- Crisp black vest & white lapel collar -->
  <path d="M198 154 L228 158 L206 212 L188 194 Z" fill="#0C0E14"/>
  <path d="M206 154 L222 156 L208 192 Z" fill="#FFFFFF"/>

  <!-- Left arm reaching forward under violin neck -->
  <path d="M196 174 C168 188, 144 202, 120 206 C112 206, 110 194, 120 188 C142 178, 168 164, 190 158 Z" fill="#D61F26"/>

  <!-- Tiny expressive head & sculpted crimson maestro hat -->
  <g transform="translate(234,126)">
    <circle cx="-4" cy="8" r="15" fill="#FFB4C6"/>
    <path d="M-20 4 C-22 -8, -4 -14, 10 -6 C4 -2, -8 0, -20 4 Z" fill="#0C0E14"/>
    <path d="M-12 -8 C0 -26, 26 -24, 30 -6 C32 4, 22 10, 12 8 C4 6, -6 0, -12 -8 Z" fill="url(#g4_suit)"/>
    <path d="M-14 8 C-10 11, -6 11, -4 8" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
  </g>

  <!-- Vibrant emerald-green Violin held across shoulder -->
  <g transform="translate(170,184) rotate(-18)">
    <rect x="-86" y="-4" width="60" height="8" rx="4" fill="#059669"/>
    <circle cx="-88" cy="0" r="8" fill="#34F59E"/>
    <circle cx="-88" cy="0" r="3.2" fill="#0C0E14"/>
    <path d="M-30 -12 C-18 -24, 4 -22, 14 -12 C22 -18, 42 -24, 54 -10 C62 0, 62 14, 52 24 C40 34, 22 30, 14 22 C4 30, -18 32, -30 20 C-38 12, -38 -4, -30 -12 Z" fill="url(#g4_violin)"/>
    <path d="M12 -4 L12 16" stroke="#FFE473" stroke-width="3.2" stroke-linecap="round"/>
    <path d="M26 2 L48 2 L46 10 L26 10 Z" fill="#0C0E14"/>
    <line x1="-82" y1="-1" x2="46" y2="3" stroke="#FFFFFF" stroke-width="1.3"/>
    <line x1="-82" y1="3" x2="46" y2="7" stroke="#FFFFFF" stroke-width="1.3"/>
  </g>

  <!-- Right bowing arm curving cleanly from shoulder to bow frog -->
  <path d="M236 168 C252 192, 244 222, 214 234 C198 240, 188 230, 194 218 C206 212, 220 202, 222 184 Z" fill="url(#g4_suit)"/>
  <!-- White cuff flash -->
  <path d="M198 214 L212 224 L204 234 L190 224 Z" fill="#FFFFFF"/>

  <!-- Long delicate violin bow drawn cleanly across strings -->
  <line x1="116" y1="146" x2="232" y2="254" stroke="#FFE473" stroke-width="3.5" stroke-linecap="round"/>
  <line x1="118" y1="150" x2="230" y2="256" stroke="#FFFFFF" stroke-width="1.5"/>

  <!-- Expressive sculpted hands gripping neck & bow -->
  <ellipse cx="118" cy="198" rx="9" ry="7" transform="rotate(-18 118 198)" fill="#FFB4C6"/>
  <ellipse cx="196" cy="224" rx="9.5" ry="7.5" transform="rotate(32 196 224)" fill="#FFB4C6"/>
</svg>
''',
    'edm': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g5_blue" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#4A7DFF"/>
      <stop offset="100%" stop-color="#1E35E0"/>
    </linearGradient>
    <linearGradient id="g5_pants" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF4733"/>
      <stop offset="65%" stop-color="#E61E1E"/>
      <stop offset="100%" stop-color="#9E0B0F"/>
    </linearGradient>
    <linearGradient id="g5_disc1" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3BF5D6"/>
      <stop offset="50%" stop-color="#C8D4FF"/>
      <stop offset="100%" stop-color="#5B4BFF"/>
    </linearGradient>
    <linearGradient id="g5_disc2" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE066"/>
      <stop offset="55%" stop-color="#FF6B4A"/>
      <stop offset="100%" stop-color="#C84BFF"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="294" cy="436" rx="44" ry="11" fill="#0C0E14"/>
  <ellipse cx="104" cy="378" rx="22" ry="7" fill="#0C0E14"/>

  <!-- Small spinning accent disc left -->
  <g transform="translate(124,234) rotate(36)">
    <ellipse cx="0" cy="0" rx="24" ry="7.5" fill="url(#g5_disc1)"/>
    <ellipse cx="0" cy="0" rx="6" ry="2.2" fill="#FFFFFF"/>
  </g>

  <!-- Large glowing coral-orange vinyl/CD disc spinning right with motion ring -->
  <g transform="translate(314,218) rotate(-38)">
    <ellipse cx="0" cy="0" rx="62" ry="20" fill="none" stroke="#FF6B4A" stroke-width="2" opacity="0.45"/>
    <ellipse cx="0" cy="0" rx="54" ry="17" fill="url(#g5_disc2)"/>
    <ellipse cx="0" cy="0" rx="34" ry="10" fill="none" stroke="#FFFFFF" stroke-width="2" opacity="0.75"/>
    <ellipse cx="0" cy="0" rx="14" ry="4.5" fill="#FFFFFF"/>
    <ellipse cx="0" cy="0" rx="5" ry="1.8" fill="#0C0E14"/>
  </g>

  <!-- Back sweeping red track-pant leg extended left -->
  <path d="M188 258 C154 282, 122 316, 98 358 L122 370 C150 338, 182 308, 212 282 Z" fill="url(#g5_pants)"/>
  <g transform="translate(104,364) rotate(-34)">
    <path d="M-18 -8 C-2 -14, 18 -10, 26 2 C30 8, 22 16, 8 16 L-20 12 Z" fill="#FFFFFF"/>
    <path d="M-18 10 L24 12" stroke="#0C0E14" stroke-width="4" stroke-linecap="round"/>
  </g>

  <!-- MASSIVE sculptural billowing front vermilion-red pant leg -->
  <path d="M196 250 C244 252, 286 286, 294 340 C298 368, 294 392, 288 408 L244 402 C240 364, 218 334, 184 308 C172 292, 178 262, 196 250 Z" fill="url(#g5_pants)"/>
  <path d="M196 312 C222 332, 244 358, 258 386 C236 376, 208 354, 190 326 Z" fill="#0C0E14"/>

  <!-- Futuristic chunky white sneaker planted right -->
  <path d="M254 404 C272 394, 304 398, 320 416 C328 426, 322 438, 302 440 L254 436 C244 428, 246 412, 254 404 Z" fill="#FFFFFF"/>
  <path d="M250 432 C272 436, 304 436, 322 428" fill="none" stroke="#0C0E14" stroke-width="4.5" stroke-linecap="round"/>
  <path d="M276 408 L286 420 M290 410 L298 422" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>

  <!-- Cobalt-blue sculpted torso & dynamic curved left arm -->
  <path d="M168 202 C186 184, 224 186, 238 214 C246 232, 240 254, 222 264 C198 272, 172 262, 164 240 C158 224, 160 210, 168 202 Z" fill="url(#g5_blue)"/>
  <path d="M174 208 C144 212, 128 228, 134 244 C140 258, 164 256, 184 242 L176 226 C164 234, 152 234, 150 228 C150 222, 164 220, 180 218 Z" fill="url(#g5_blue)"/>

  <!-- Tiny expressive dark head with bun & glowing visor line -->
  <circle cx="192" cy="176" r="15" fill="#0C0E14"/>
  <circle cx="178" cy="166" r="8.5" fill="#0C0E14"/>
  <path d="M196 174 L206 172" stroke="#3BF5D6" stroke-width="3.5" stroke-linecap="round"/>

  <!-- Hero cobalt-blue arm thrusting straight UP to balance overhead disc -->
  <path d="M224 216 C252 198, 266 164, 262 122 C260 106, 240 104, 236 122 C230 144, 224 176, 206 196 Z" fill="url(#g5_blue)"/>
  <!-- Tapered pointing fingertip touching center of top disc -->
  <path d="M238 122 C238 104, 246 82, 250 74 C254 70, 258 84, 260 104 C262 114, 262 124, 252 128 Z" fill="#3B66FF"/>

  <!-- ICONIC HERO SPINNING HOLOGRAPHIC DISC ON FINGERTIP -->
  <g transform="translate(252,72) rotate(-8)">
    <ellipse cx="0" cy="0" rx="70" ry="18" fill="url(#g5_disc1)"/>
    <ellipse cx="0" cy="0" rx="46" ry="11" fill="none" stroke="#FFFFFF" stroke-width="2.5" opacity="0.8"/>
    <ellipse cx="0" cy="0" rx="18" ry="5" fill="#FFFFFF"/>
    <ellipse cx="0" cy="0" rx="6" ry="2" fill="#0C0E14"/>
  </g>
</svg>
''',
    'forro_accordion': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g2_arm" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE169"/>
      <stop offset="65%" stop-color="#FFB703"/>
      <stop offset="100%" stop-color="#F48C06"/>
    </linearGradient>
    <linearGradient id="g2_vest" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#3B66FF"/>
      <stop offset="100%" stop-color="#192BC2"/>
    </linearGradient>
    <linearGradient id="g2_bellows" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#34F59E"/>
      <stop offset="50%" stop-color="#00C896"/>
      <stop offset="100%" stop-color="#1A8FE3"/>
    </linearGradient>
    <linearGradient id="g2_pants" x1="0%" y1="0%" x2="0%" y2="100%">
      <stop offset="0%" stop-color="#FF3B30"/>
      <stop offset="100%" stop-color="#C81912"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="152" cy="436" rx="44" ry="11" fill="#0C0E14"/>
  <ellipse cx="256" cy="410" rx="34" ry="9" fill="#0C0E14"/>

  <!-- Cobalt-blue broad chest/vest -->
  <path d="M122 144 C150 116, 232 114, 266 140 C282 154, 284 198, 266 232 C238 256, 158 260, 128 234 C108 212, 106 162, 122 144 Z" fill="url(#g2_vest)"/>

  <!-- Tiny expressive mustachioed head with pompadour -->
  <g transform="translate(184,102)">
    <path d="M-16 -2 C-20 -20, 6 -26, 18 -14 C24 -8, 18 4, 8 6 C-4 8, -14 6, -16 -2 Z" fill="#0C0E14"/>
    <path d="M-10 -2 C-10 -12, 12 -14, 14 0 C16 14, 8 24, -2 24 C-10 24, -12 12, -10 -2 Z" fill="#FFD166"/>
    <circle cx="-11" cy="8" r="3.5" fill="#F48C06"/>
    <circle cx="4" cy="4" r="2.1" fill="#0C0E14"/>
    <circle cx="11" cy="4" r="2.1" fill="#0C0E14"/>
    <path d="M-2 12 C4 8, 12 8, 18 13 C12 15, 4 15, -2 12 Z" fill="#0C0E14"/>
  </g>

  <!-- Back leg stepping out-right with tapered ankle -->
  <path d="M214 264 C244 282, 262 316, 260 358 L234 360 C232 328, 214 304, 194 286 Z" fill="#B81612"/>
  <path d="M238 358 L254 356 L258 394 L240 394 Z" fill="url(#g2_arm)"/>
  <!-- Back coral strapped sandal -->
  <path d="M226 394 C240 384, 268 386, 280 398 C284 404, 276 412, 256 412 L222 408 C216 404, 218 398, 226 394 Z" fill="#FF6B35"/>
  <path d="M232 396 C244 390, 260 392, 270 398 M224 406 L278 408" fill="none" stroke="#0C0E14" stroke-width="2.5" stroke-linecap="round"/>

  <!-- Front bold red tapered trouser leg -->
  <path d="M148 262 C170 258, 204 262, 210 282 C200 320, 188 350, 180 382 L142 378 C142 338, 142 298, 148 262 Z" fill="url(#g2_pants)"/>
  <path d="M150 378 L170 378 L168 416 L146 416 Z" fill="url(#g2_arm)"/>
  <!-- Foreground sculpted sandal -->
  <path d="M114 422 C132 404, 168 402, 184 418 C192 426, 186 436, 162 438 L112 436 C104 432, 106 426, 114 422 Z" fill="#FF6B35"/>
  <path d="M126 420 C142 414, 162 414, 174 422 M136 412 L164 412 M112 432 L182 434" fill="none" stroke="#0C0E14" stroke-width="2.6" stroke-linecap="round"/>

  <!-- Sweeping right golden arm hugging bass side -->
  <path d="M244 128 C278 114, 314 136, 318 178 C320 212, 298 236, 266 240 L254 202 C274 196, 280 174, 266 156 Z" fill="url(#g2_arm)"/>

  <!-- Lush Curved Accordion -->
  <g transform="translate(210,214) rotate(-18)">
    <path d="M-64 -44 C-24 -60, 32 -56, 72 -34 L62 48 C24 30, -24 28, -60 44 Z" fill="url(#g2_bellows)"/>
    <path d="M-44 -48 L-40 38 M-24 -52 L-22 34 M-4 -54 L-4 32 M16 -52 L14 34 M36 -48 L32 38 M54 -40 L48 44" stroke="#0B4F3E" stroke-width="3" stroke-linecap="round" opacity="0.55"/>
    <path d="M-34 -50 L-31 36 M-14 -53 L-13 33 M6 -53 L5 33 M26 -50 L23 36 M45 -44 L40 41" stroke="#B8FFE0" stroke-width="2.2" stroke-linecap="round" opacity="0.7"/>
    <!-- White keyboard panel -->
    <path d="M-84 -40 C-86 -46, -72 -50, -60 -46 L-56 46 C-68 50, -82 48, -84 40 Z" fill="#FFFFFF"/>
    <path d="M-78 -30 L-62 -30 M-78 -16 L-62 -16 M-78 -2 L-62 -2 M-78 12 L-62 12 M-78 26 L-62 26" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>
    <rect x="-78" y="-25" width="9" height="5" rx="1.5" fill="#0C0E14"/>
    <rect x="-78" y="-11" width="9" height="5" rx="1.5" fill="#0C0E14"/>
    <rect x="-78" y="17" width="9" height="5" rx="1.5" fill="#0C0E14"/>
    <!-- Right bass panel -->
    <path d="M68 -36 C82 -32, 92 -22, 90 36 C88 46, 74 52, 60 48 Z" fill="#00A86B"/>
    <circle cx="76" cy="-14" r="3" fill="#FFFFFF"/>
    <circle cx="76" cy="0" r="3" fill="#FFFFFF"/>
    <circle cx="76" cy="14" r="3" fill="#FFFFFF"/>
    <circle cx="76" cy="28" r="3" fill="#FFFFFF"/>
  </g>

  <!-- Right hand gripping bass side -->
  <path d="M276 200 C292 198, 304 208, 300 222 C296 234, 280 238, 266 232 Z" fill="#FFD166"/>
  <path d="M276 212 L294 210 M274 222 L292 220" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>

  <!-- MASSIVE sweeping foreground left golden arm & sculpted playing hand -->
  <path d="M128 138 C86 154, 66 202, 86 244 C102 276, 144 286, 174 274 L168 232 C146 238, 128 228, 124 206 C120 184, 134 166, 152 154 Z" fill="url(#g2_arm)"/>
  <path d="M158 236 C176 226, 198 234, 202 248 C204 260, 188 274, 166 274 Z" fill="#FFE169"/>
  <path d="M174 242 L196 244 M174 252 L194 254 M172 262 L188 264" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>
</svg>
''',
    'forro_triangle': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g3_skin" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFE473"/>
      <stop offset="65%" stop-color="#FFB703"/>
      <stop offset="100%" stop-color="#F48C06"/>
    </linearGradient>
    <linearGradient id="g3_skirt" x1="15%" y1="0%" x2="85%" y2="100%">
      <stop offset="0%" stop-color="#FF3B30"/>
      <stop offset="65%" stop-color="#D91E18"/>
      <stop offset="100%" stop-color="#8F0E0E"/>
    </linearGradient>
    <linearGradient id="g3_tri" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#38F9D7"/>
      <stop offset="100%" stop-color="#4361EE"/>
    </linearGradient>
    <linearGradient id="g3_shoe" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF7B29"/>
      <stop offset="100%" stop-color="#D9381E"/>
    </linearGradient>
  </defs>

  <!-- Crisp dark ground shadows -->
  <ellipse cx="178" cy="436" rx="44" ry="12" fill="#0C0E14"/>
  <ellipse cx="274" cy="368" rx="28" ry="8" fill="#0C0E14" opacity="0.9"/>

  <!-- Delicate chime spark near triangle -->
  <path d="M84 152 C74 166, 74 184, 84 198" fill="none" stroke="#38F9D7" stroke-width="3.2" stroke-linecap="round"/>
  <circle cx="94" cy="134" r="4.5" fill="#FFE473"/>

  <!-- Playful swirling black braided ponytail -->
  <path d="M236 130 C258 130, 272 150, 290 144 C302 140, 300 122, 286 122 C274 122, 270 134, 256 138 C246 140, 238 136, 234 132 Z" fill="#0C0E14"/>
  <circle cx="294" cy="134" r="7.5" fill="#0C0E14"/>
  <circle cx="280" cy="144" r="6.5" fill="#0C0E14"/>

  <!-- Back curved golden dancing leg kicking out-right -->
  <path d="M214 270 C246 280, 270 306, 276 342 L248 350 C240 322, 220 302, 196 292 Z" fill="url(#g3_skin)"/>
  <!-- Back chunky orange heel sandal -->
  <path d="M242 346 C256 338, 280 340, 294 352 C298 358, 290 368, 272 368 L240 364 C234 358, 236 350, 242 346 Z" fill="url(#g3_shoe)"/>
  <path d="M250 346 C262 342, 276 344, 284 352" fill="none" stroke="#FFE473" stroke-width="2.5" stroke-linecap="round"/>

  <!-- Front graceful S-curved golden leg stepping firmly -->
  <path d="M180 282 C170 324, 168 366, 164 408 L194 412 C202 368, 214 324, 224 278 Z" fill="url(#g3_skin)"/>
  <!-- Chunky sculpted orange wedged sandal -->
  <path d="M144 416 C160 398, 196 398, 210 414 C216 424, 204 438, 178 438 L144 434 C136 428, 138 422, 144 416 Z" fill="url(#g3_shoe)"/>
  <path d="M154 414 C168 408, 190 408, 202 416 M146 430 L206 432" fill="none" stroke="#0C0E14" stroke-width="2.5" stroke-linecap="round"/>
  <path d="M158 412 C172 406, 188 406, 198 412" fill="none" stroke="#FFE473" stroke-width="3" stroke-linecap="round"/>

  <!-- Dark dramatic underside of swirling skirt -->
  <path d="M124 294 C162 314, 232 310, 274 280 C260 262, 238 256, 200 262 C164 268, 138 278, 124 294 Z" fill="#0C0E14"/>

  <!-- Sweeping twirling diagonal flared crimson skirt -->
  <path d="M182 214 C200 210, 224 210, 238 220 C262 238, 278 262, 276 282 C232 298, 162 304, 122 292 C128 264, 152 234, 182 214 Z" fill="url(#g3_skirt)"/>
  <path d="M186 220 C202 238, 206 266, 196 294 C220 294, 248 288, 268 278 C262 254, 246 232, 226 220 Z" fill="#FF595E" opacity="0.55"/>

  <!-- Slender S-curved waist & cropped red bandeau top -->
  <path d="M190 150 C206 142, 232 148, 240 166 C246 184, 242 204, 234 218 L184 218 C184 198, 182 168, 190 150 Z" fill="url(#g3_skin)"/>
  <path d="M184 166 C202 160, 228 162, 242 172 L238 196 C222 190, 198 190, 182 196 Z" fill="#E62429"/>

  <!-- Left graceful curved arm holding metallic triangle -->
  <path d="M192 158 C164 148, 138 144, 120 152 C110 158, 112 172, 126 174 C146 176, 168 176, 190 180 Z" fill="url(#g3_skin)"/>
  <!-- Hand pinching top of triangle -->
  <circle cx="118" cy="160" r="8.5" fill="#FFE473"/>

  <!-- Metallic cyan-mint musical triangle -->
  <path d="M118 164 L94 214 L152 214 L124 168" fill="none" stroke="url(#g3_tri)" stroke-width="6.5" stroke-linejoin="round" stroke-linecap="round"/>
  <path d="M118 164 L94 214" fill="none" stroke="#B8FFF4" stroke-width="2" stroke-linecap="round"/>

  <!-- Right sweeping arm tapping triangle with striker -->
  <path d="M236 168 C256 186, 250 208, 222 214 C196 220, 174 212, 158 202 L162 188 C186 196, 208 198, 222 190 C228 186, 226 176, 218 170 Z" fill="#FFB703"/>
  <circle cx="158" cy="196" r="8.5" fill="#FFE473"/>
  <line x1="158" y1="196" x2="128" y2="206" stroke="#2AF598" stroke-width="4.5" stroke-linecap="round"/>

  <!-- Tiny expressive head & vibrant green domed cap -->
  <circle cx="216" cy="124" r="16" fill="url(#g3_skin)"/>
  <path d="M204 126 C206 130, 212 131, 215 128" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
  <circle cx="207" cy="121" r="2" fill="#0C0E14"/>
  <path d="M196 116 C200 96, 232 94, 240 114 C228 116, 210 118, 196 116 Z" fill="#18C97E"/>
  <path d="M202 112 C214 106, 226 106, 236 112" fill="none" stroke="#FFE473" stroke-width="2.5" stroke-linecap="round"/>
</svg>
''',
    'hiphop': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g1_hand" x1="10%" y1="5%" x2="90%" y2="95%">
      <stop offset="0%" stop-color="#FFD1EA"/>
      <stop offset="50%" stop-color="#FF8AC2"/>
      <stop offset="100%" stop-color="#E64997"/>
    </linearGradient>
    <linearGradient id="g1_sleeve" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#C8B6FF"/>
      <stop offset="55%" stop-color="#7B6FFF"/>
      <stop offset="100%" stop-color="#2EE59D"/>
    </linearGradient>
    <linearGradient id="g1_jacket" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#2AF598"/>
      <stop offset="100%" stop-color="#00A36C"/>
    </linearGradient>
    <linearGradient id="g1_pants" x1="10%" y1="0%" x2="90%" y2="100%">
      <stop offset="0%" stop-color="#3A4BFF"/>
      <stop offset="55%" stop-color="#2025B8"/>
      <stop offset="100%" stop-color="#11136E"/>
    </linearGradient>
    <linearGradient id="g1_pants_hi" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#6175FF"/>
      <stop offset="100%" stop-color="#242DC9"/>
    </linearGradient>
    <linearGradient id="g1_red" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF4B3E"/>
      <stop offset="100%" stop-color="#C81912"/>
    </linearGradient>
  </defs>

  <!-- Crisp grounded cast shadow -->
  <path d="M188 434 C216 426, 256 428, 272 438 C278 444, 256 452, 222 452 C192 452, 174 442, 188 434 Z" fill="#0C0E14"/>

  <!-- Back hair sweep -->
  <path d="M148 164 C122 166, 98 184, 88 206 C108 210, 134 202, 154 188 Z" fill="#0C0E14"/>

  <!-- Extended right arm sweeping horizontally out-right -->
  <path d="M206 196 C242 186, 280 190, 312 204 C320 210, 318 228, 302 232 C268 236, 234 230, 200 222 Z" fill="url(#g1_sleeve)"/>
  <!-- Expressive splayed right hand -->
  <path d="M304 202 C318 190, 336 188, 342 196 C346 202, 334 210, 324 212 C340 210, 354 215, 354 223 C354 230, 338 230, 324 226 C338 233, 346 242, 338 248 C330 253, 316 243, 304 232 C296 226, 296 210, 304 202 Z" fill="url(#g1_hand)"/>

  <!-- Back leg folded sharply & kicking right -->
  <path d="M184 260 C216 248, 248 264, 258 292 C262 308, 254 324, 238 330 L220 306 C214 294, 198 286, 178 286 Z" fill="#11136E"/>
  <!-- Mid-air sleek kicking sneaker -->
  <g transform="translate(242,324) rotate(48)">
    <path d="M-10 -8 C10 -18, 42 -14, 56 2 C62 10, 54 24, 36 24 L-14 18 C-20 12, -18 -2, -10 -8 Z" fill="#FFFFFF"/>
    <path d="M-14 13 L52 17 C50 24, 32 28, 12 26 L-14 20 Z" fill="url(#g1_red)"/>
    <path d="M6 -8 L15 6 M18 -6 L25 7 M29 -3 L35 9" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>
    <path d="M-12 12 L52 16" stroke="#0C0E14" stroke-width="1.6"/>
  </g>

  <!-- Main front folded baggy pants (sharp S-curve fold) -->
  <path d="M164 252 C122 262, 88 294, 96 334 C104 366, 152 384, 184 404 L212 374 C182 356, 154 338, 152 322 C150 306, 186 294, 224 278 C236 270, 228 242, 204 244 Z" fill="url(#g1_pants)"/>
  <path d="M164 252 C192 244, 220 246, 228 262 C218 278, 178 292, 144 310 C136 288, 144 262, 164 252 Z" fill="url(#g1_pants_hi)"/>
  <path d="M138 332 C154 340, 174 352, 194 366" fill="none" stroke="#0C0E14" stroke-width="2.5" stroke-linecap="round" opacity="0.4"/>

  <!-- Fiery red ankle sock cuff -->
  <path d="M180 398 L208 370 L226 394 L200 420 Z" fill="url(#g1_red)"/>

  <!-- Planted foreground sleek sneaker -->
  <path d="M196 418 C206 402, 232 396, 252 410 C266 420, 268 436, 248 442 L196 440 C186 436, 188 426, 196 418 Z" fill="#FFFFFF"/>
  <path d="M192 434 L260 435 C258 442, 240 446, 218 446 L194 442 Z" fill="#0C0E14"/>
  <path d="M214 408 L223 422 M226 408 L233 422 M238 410 L243 422" stroke="#0C0E14" stroke-width="2.2" stroke-linecap="round"/>

  <!-- Tapered dynamic emerald jacket torso -->
  <path d="M154 180 C176 164, 214 166, 228 192 C236 212, 226 244, 206 258 C184 268, 158 258, 150 234 C144 214, 144 192, 154 180 Z" fill="url(#g1_jacket)"/>
  <path d="M170 214 C188 228, 212 232, 228 222 C222 242, 208 256, 188 260 C172 248, 166 232, 170 214 Z" fill="#048052" opacity="0.5"/>

  <!-- Tiny expressive head & cap tucked by shoulder -->
  <circle cx="144" cy="176" r="15.5" fill="#FF92C2"/>
  <path d="M144 172 L159 170 C161 174, 159 178, 153 179 L144 178 Z" fill="#0C0E14"/>
  <path d="M122 170 C128 152, 152 148, 162 162 L170 168 C152 164, 134 166, 118 174 Z" fill="#05A66B"/>
  <path d="M124 168 C138 162, 152 160, 162 163" fill="none" stroke="#0C0E14" stroke-width="2.2"/>

  <!-- HUGE billowing lavender-to-mint foreshortened sleeve rising to top-left -->
  <path d="M188 188 C208 162, 238 124, 232 90 C226 62, 194 56, 172 78 C156 96, 162 134, 156 172 C162 188, 178 196, 188 188 Z" fill="url(#g1_sleeve)"/>
  <path d="M180 86 C198 70, 218 76, 220 98 C222 120, 198 150, 184 172" fill="none" stroke="#E2DAFF" stroke-width="3.5" stroke-linecap="round" opacity="0.55"/>

  <!-- ICONIC SCULPTURAL FORESHORTENED PINK HAND (clean editorial fingers) -->
  <g>
    <!-- Sculpted wrist & palm mass -->
    <path d="M142 78 C160 54, 198 48, 216 68 C230 84, 222 114, 196 126 C170 138, 134 130, 128 108 C124 96, 132 88, 142 78 Z" fill="url(#g1_hand)"/>
    <!-- Index finger reaching foreshortened left -->
    <path d="M146 74 C128 66, 108 72, 108 86 C108 98, 126 102, 146 96 Z" fill="#FFA8D4"/>
    <!-- Middle finger arcing top-left -->
    <path d="M158 64 C146 48, 158 36, 174 44 C186 50, 188 66, 178 76 Z" fill="#FFC4E3"/>
    <!-- Ring finger arcing top-right -->
    <path d="M182 54 C186 40, 206 42, 212 58 C216 68, 208 82, 194 84 Z" fill="#FFB0D9"/>
    <!-- Thumb sweeping cleanly bottom-left -->
    <path d="M150 116 C128 124, 114 114, 116 102 C118 92, 136 94, 154 104 Z" fill="#FF84BE"/>
    <!-- Crisp minimal editorial fold lines -->
    <path d="M126 84 C140 80, 156 84, 166 94 M162 64 C174 64, 186 70, 192 82 M128 110 C138 108, 148 110, 156 114" fill="none" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>
    <!-- Fingernail highlight ovals -->
    <ellipse cx="118" cy="84" rx="5" ry="3.5" fill="#FFE6F2"/>
    <ellipse cx="164" cy="48" rx="5" ry="3.5" transform="rotate(-24 164 48)" fill="#FFE6F2"/>
    <ellipse cx="198" cy="52" rx="5" ry="3.5" transform="rotate(20 198 52)" fill="#FFE6F2"/>
  </g>
</svg>
''',
    'metal': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g10_red" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FF3B30"/>
      <stop offset="100%" stop-color="#B80C09"/>
    </linearGradient>
    <linearGradient id="g10_guitar" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#34F59E"/>
      <stop offset="52%" stop-color="#00C896"/>
      <stop offset="100%" stop-color="#FF47A3"/>
    </linearGradient>
    <linearGradient id="g10_neck" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#34F59E"/>
      <stop offset="100%" stop-color="#7BF1A8"/>
    </linearGradient>
  </defs>

  <!-- Crisp heavy dark ground shadows -->
  <ellipse cx="106" cy="402" rx="34" ry="9" fill="#0C0E14"/>
  <ellipse cx="280" cy="436" rx="58" ry="15" fill="#0C0E14"/>

  <!-- Electric shred spark accents -->
  <path d="M326 116 L342 96 M346 132 L368 126" stroke="#34F59E" stroke-width="3.8" stroke-linecap="round"/>

  <!-- Left wide power-stance sculpted black leg -->
  <path d="M168 264 C132 276, 102 308, 96 356 L138 364 C144 332, 162 310, 192 296 Z" fill="#0C0E14"/>
  <!-- Left white & mint chunky high-top -->
  <path d="M80 374 C92 356, 126 354, 140 372 C146 382, 138 398, 116 400 L78 396 C72 388, 74 380, 80 374 Z" fill="#FFFFFF"/>
  <path d="M78 390 L138 392" stroke="#00C896" stroke-width="5" stroke-linecap="round"/>
  <path d="M96 364 L104 378 M110 364 L116 378" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>

  <!-- Right massive bulbous black power-stance leg -->
  <path d="M198 258 C236 270, 266 308, 274 364 L224 374 C218 334, 200 306, 174 288 Z" fill="#0C0E14"/>

  <!-- ICONIC MASSIVE FORESHORTENED WHITE & NEON-MINT HIGH-TOP SNEAKER -->
  <g transform="translate(268,396) rotate(-8)">
    <path d="M-32 -44 L16 -46 L24 -12 L-38 -10 Z" fill="#2AF598"/>
    <path d="M-38 -14 C-16 -24, 18 -20, 32 -2 C46 16, 44 38, 22 44 C-4 50, -38 46, -48 30 C-56 16, -50 -6, -38 -14 Z" fill="#FFFFFF"/>
    <path d="M-48 26 C-30 42, 8 44, 34 32 C32 44, 8 52, -20 50 C-42 48, -54 38, -48 26 Z" fill="#0C0E14"/>
    <path d="M-20 -18 L12 -14 M-22 -4 L16 0 M-22 10 L18 14" stroke="#0C0E14" stroke-width="2.6" stroke-linecap="round"/>
  </g>

  <!-- Crimson-red shirt torso leaned fiercely forward -->
  <path d="M150 176 C172 152, 226 154, 242 186 C252 212, 244 252, 218 272 C190 282, 160 272, 146 246 C136 222, 138 192, 150 176 Z" fill="url(#g10_red)"/>
  <path d="M160 176 C182 162, 216 164, 232 182 L214 204 C194 192, 174 194, 156 206 Z" fill="#FFFFFF"/>

  <!-- Flowing whip-like jet-black headbanging hair streaming left (smooth curves!) -->
  <path d="M176 146 C150 132, 114 142, 88 164 C104 166, 122 166, 138 174 C116 180, 96 196, 86 218 C114 218, 144 206, 168 184 C180 172, 184 156, 176 146 Z" fill="#0C0E14"/>
  <!-- Tiny intense rock face -->
  <circle cx="176" cy="158" r="14.5" fill="#FFD6BA"/>
  <path d="M178 156 L186 158" stroke="#0C0E14" stroke-width="2.4" stroke-linecap="round"/>
  <ellipse cx="182" cy="166" rx="4.2" ry="3.2" fill="#0C0E14"/>

  <!-- Jagged Neon-Mint & Hot-Pink Electric Metal Guitar thrusting up-right -->
  <g transform="translate(212,226) rotate(-32)">
    <rect x="44" y="-9" width="112" height="16" rx="3" fill="url(#g10_neck)"/>
    <path d="M152 -12 L182 -26 L176 8 L152 10 Z" fill="#34F59E"/>
    <circle cx="162" cy="-22" r="3" fill="#0C0E14"/>
    <circle cx="170" cy="-25" r="3" fill="#0C0E14"/>
    <circle cx="178" cy="-28" r="3" fill="#0C0E14"/>
    <path d="M-74 -30 L-12 -18 L24 -42 L56 -16 L50 24 L8 42 L-30 22 L-64 38 L-56 4 Z" fill="url(#g10_guitar)"/>
    <path d="M-12 -18 L24 -42 L48 -14 L18 10 L-14 4 Z" fill="#FF47A3" opacity="0.78"/>
    <rect x="-12" y="-12" width="12" height="24" rx="2" fill="#0C0E14"/>
    <rect x="14" y="-12" width="12" height="24" rx="2" fill="#0C0E14"/>
    <rect x="-36" y="-14" width="10" height="28" rx="2" fill="#FFFFFF"/>
    <path d="M64 -8 L64 6 M82 -8 L82 6 M100 -8 L100 6 M118 -8 L118 6 M136 -8 L136 6" stroke="#0C0E14" stroke-width="1.8" opacity="0.6"/>
    <line x1="-32" y1="-4" x2="154" y2="-4" stroke="#FFFFFF" stroke-width="1.2"/>
    <line x1="-32" y1="0" x2="154" y2="0" stroke="#FFFFFF" stroke-width="1.2"/>
    <line x1="-32" y1="4" x2="154" y2="4" stroke="#FFFFFF" stroke-width="1.2"/>
  </g>

  <!-- Shredding red sleeves & sculpted hands gripping neck & strings -->
  <path d="M234 186 C262 172, 286 164, 302 164 C308 166, 308 182, 294 188 C276 196, 256 204, 236 212 Z" fill="url(#g10_red)"/>
  <ellipse cx="300" cy="174" rx="12" ry="9" transform="rotate(-24 300 174)" fill="#FFD6BA"/>

  <path d="M150 198 C134 226, 146 254, 184 252 C202 250, 214 240, 214 228 L196 218 C186 226, 174 226, 170 214 C168 206, 172 198, 178 192 Z" fill="url(#g10_red)"/>
  <ellipse cx="206" cy="232" rx="13" ry="10" transform="rotate(-14 206 232)" fill="#FFD6BA"/>
</svg>
''',
    'pop': r'''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 480" width="400" height="480">
  <defs>
    <linearGradient id="g8_blue" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#4A7DFF"/>
      <stop offset="100%" stop-color="#1E35E0"/>
    </linearGradient>
    <linearGradient id="g8_sash" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#2AF598"/>
      <stop offset="55%" stop-color="#9EF7D2"/>
      <stop offset="100%" stop-color="#C8B6FF"/>
    </linearGradient>
    <linearGradient id="g8_flares" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#FFF5BA"/>
      <stop offset="65%" stop-color="#FFE066"/>
      <stop offset="100%" stop-color="#F4B942"/>
    </linearGradient>
    <linearGradient id="g8_boot" x1="15%" y1="0%" x2="85%" y2="100%">
      <stop offset="0%" stop-color="#FFD166"/>
      <stop offset="55%" stop-color="#FF9F1C"/>
      <stop offset="100%" stop-color="#E85D04"/>
    </linearGradient>
  </defs>

  <!-- Crisp heavy dark ground shadows beneath massive platform boots -->
  <ellipse cx="144" cy="436" rx="64" ry="16" fill="#0C0E14"/>
  <ellipse cx="272" cy="402" rx="44" ry="11" fill="#0C0E14"/>

  <!-- Right sweeping arm gesturing gracefully out -->
  <path d="M226 184 C256 200, 286 202, 306 182 C314 172, 304 156, 290 164 C276 172, 258 174, 234 166 Z" fill="url(#g8_blue)"/>
  <path d="M298 162 C308 148, 326 146, 330 156 C332 162, 322 168, 316 170 C326 170, 334 176, 328 182 C320 188, 306 182, 298 174 Z" fill="#1E35E0"/>

  <!-- Left arm raised high holding golden mic -->
  <path d="M188 180 C156 170, 140 142, 152 106 C158 90, 178 94, 178 112 C178 132, 184 150, 204 164 Z" fill="url(#g8_blue)"/>
  <g transform="translate(160,82) rotate(-32)">
    <rect x="-4" y="4" width="8" height="22" rx="3" fill="#0C0E14"/>
    <circle cx="0" cy="-2" r="10" fill="#FFE066"/>
    <path d="M-9 -2 L9 -2" stroke="#E85D04" stroke-width="2.4"/>
  </g>
  <circle cx="164" cy="98" r="9.5" fill="#4A7DFF"/>

  <!-- Back yellow wide flared trouser leg -->
  <path d="M214 246 C248 274, 266 320, 274 366 L224 372 C220 330, 206 296, 188 268 Z" fill="#F4C95D"/>
  <path d="M234 366 C252 356, 282 358, 296 376 C304 388, 298 402, 276 404 L232 398 C224 388, 226 374, 234 366 Z" fill="url(#g8_boot)"/>
  <path d="M242 372 C258 368, 276 372, 286 382" fill="none" stroke="#FFF3B0" stroke-width="3.5" stroke-linecap="round" opacity="0.7"/>

  <!-- Front sweeping wide lemon-yellow bell-bottom trouser -->
  <path d="M174 248 C148 286, 134 334, 118 386 L202 392 C196 340, 202 294, 218 256 Z" fill="url(#g8_flares)"/>
  <path d="M176 274 C164 308, 156 346, 152 384" fill="none" stroke="#FFFFFF" stroke-width="4" stroke-linecap="round" opacity="0.6"/>

  <!-- ICONIC MASSIVE GLOSSY PLATFORM BOOT FOREGROUND -->
  <path d="M116 382 C136 352, 182 350, 198 378 C210 398, 208 426, 182 438 C154 450, 108 446, 94 426 C84 410, 98 394, 116 382 Z" fill="url(#g8_boot)"/>
  <path d="M114 404 C132 388, 166 388, 182 406" fill="none" stroke="#FFF3B0" stroke-width="6" stroke-linecap="round" opacity="0.75"/>
  <path d="M96 422 C116 440, 162 442, 194 426 C192 440, 166 448, 134 446 C108 444, 94 434, 96 422 Z" fill="#C44900"/>

  <!-- Sculptural cobalt torso -->
  <path d="M186 164 C204 152, 232 156, 240 178 C246 198, 238 232, 218 254 C196 262, 174 252, 170 228 C166 206, 174 174, 186 164 Z" fill="url(#g8_blue)"/>

  <!-- Flowing organic asymmetrical emerald-to-lavender ruffled wrap tunic (NOT a stiff triangle) -->
  <path d="M192 172 C214 172, 238 186, 254 214 C264 232, 260 250, 244 256 C228 262, 210 274, 186 286 C174 268, 174 232, 182 198 C184 186, 186 176, 192 172 Z" fill="url(#g8_sash)"/>
  <path d="M198 188 C216 196, 232 214, 242 238" fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round" opacity="0.55"/>

  <!-- Sleek chic dark bob hair & expressive teal-lit face looking up-left -->
  <path d="M198 134 C208 118, 234 120, 242 138 C248 152, 242 168, 224 170 C216 170, 212 166, 210 158 C200 156, 194 146, 198 134 Z" fill="#0C0E14"/>
  <path d="M198 138 C208 134, 218 140, 216 152 C214 160, 204 162, 198 156 C194 150, 194 142, 198 138 Z" fill="#38F9D7"/>
  <circle cx="203" cy="145" r="2.1" fill="#0C0E14"/>
  <path d="M199 151 C202 154, 206 154, 208 151" fill="none" stroke="#0C0E14" stroke-width="2" stroke-linecap="round"/>
</svg>
''',
  };
}
