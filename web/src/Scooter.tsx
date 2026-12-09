import type { Level } from './telemetry'

/** Side view. The glowing block is the battery, under the seat. */
export function Scooter({ level, off }: { level: Level; off: boolean }) {
  return (
    <svg className={`scooter ${off ? 'off' : level}`} viewBox="40 20 560 370" role="img" aria-label="Scooter with its battery under the seat">
      <defs>
        <linearGradient id="body" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stopColor="#3a4955" /><stop offset=".45" stopColor="#222e38" /><stop offset="1" stopColor="#141c23" /></linearGradient>
        <linearGradient id="apron" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#4a5b68" /><stop offset=".5" stopColor="#26333d" /><stop offset="1" stopColor="#151d24" /></linearGradient>
        <radialGradient id="glow"><stop offset="0" stopColor="currentColor" stopOpacity=".5" /><stop offset="1" stopColor="currentColor" stopOpacity="0" /></radialGradient>
      </defs>
      <ellipse cx="322" cy="374" rx="250" ry="9" fill="#000" opacity=".45" />
      {[[152, 312], [506, 312]].map(([x, y]) => (
        <g key={x}>
          <circle cx={x} cy={y} r="60" fill="#06090c" /><circle cx={x} cy={y} r="59" fill="none" stroke="#2a3640" strokeWidth="2" />
          <circle cx={x} cy={y} r="39" fill="#131b22" stroke="#34424d" strokeWidth="2" />
          {[0, 72, 144, 216, 288].map((a) => <path key={a} d={`M${x} ${y - 12}V${y - 37}`} stroke="#46555f" strokeWidth="5" strokeLinecap="round" transform={`rotate(${a} ${x} ${y})`} />)}
          <circle cx={x} cy={y} r={x < 300 ? 17 : 10} fill="#2b3842" stroke="#51616c" strokeWidth="2" />
        </g>
      ))}
      <path d="M152 312 L246 292" stroke="#2b3842" strokeWidth="14" strokeLinecap="round" />
      <path d="M506 312 L470 196" stroke="#3b4a55" strokeWidth="11" strokeLinecap="round" />
      <path d="M462 130 L444 84" stroke="#2b3842" strokeWidth="11" strokeLinecap="round" />
      {/* floorboard */}
      <path d="M236 290 C262 286 300 288 330 288 L414 288 C426 288 432 282 436 272 L452 284 C446 306 434 318 414 318 L256 318 C240 318 230 302 236 290Z" fill="url(#body)" stroke="#42525e" strokeWidth="1.5" />
      {/* rear body */}
      <path d="M78 226 C84 196 120 180 172 178 L308 180 C326 181 334 194 328 212 L308 270 C302 288 290 304 268 308 L232 308 C226 262 194 236 154 236 C130 236 112 244 98 258 C84 254 74 244 78 226Z" fill="url(#body)" stroke="#4b5c68" strokeWidth="1.5" />
      {/* seat */}
      <path d="M98 182 C110 158 150 148 196 154 C232 158 262 150 296 156 C318 160 326 174 314 184 L172 180Z" fill="#0c1217" stroke="#33414c" strokeWidth="1.5" strokeLinejoin="round" />
      <path d="M80 222 C82 210 90 202 100 198 L104 214 C96 218 88 224 84 234Z" fill="#ff5d62" opacity=".85" />
      {/* front apron */}
      <path d="M414 290 C420 226 430 164 446 124 C452 108 474 104 484 120 C500 146 508 184 508 222 C486 222 468 234 458 256 C452 270 450 292 436 306Z" fill="url(#apron)" stroke="#4b5c68" strokeWidth="1.5" />
      <path d="M488 146 C496 162 501 178 503 194 L490 186 C488 172 486 160 480 148Z" fill="#eef7f1" opacity=".92" />
      {/* front mudguard */}
      <path d="M444 286 C452 250 484 238 514 244 C546 250 566 270 572 296 C554 276 534 264 508 262 C480 260 460 270 444 286Z" fill="url(#body)" stroke="#4b5c68" strokeWidth="1.5" />
      {/* handlebar and mirror */}
      <path d="M452 88 C436 78 418 80 404 92" fill="none" stroke="#33414c" strokeWidth="10" strokeLinecap="round" />
      <path d="M436 82 L428 52" stroke="#33414c" strokeWidth="4" /><ellipse cx="424" cy="44" rx="17" ry="11" fill="#1c262e" stroke="#4b5c68" strokeWidth="1.5" transform="rotate(-14 424 44)" />
      {/* battery */}
      <ellipse cx="256" cy="238" rx="120" ry="88" fill="url(#glow)" />
      <g className="pack">
        <rect x="212" y="206" width="90" height="64" rx="10" fill="#0a1014" stroke="currentColor" strokeWidth="2.5" />
        {[0, 1, 2, 3].flatMap((c) => [0, 1, 2].map((r) => <circle key={`${c}${r}`} cx={227 + c * 20} cy={220.5 + r * 17.500} r="6" fill="currentColor" />))}
      </g>
    </svg>
  )
}
