// Reglas puras para derivar alertas meteorológicas a partir del pronóstico diario (formato Open-Meteo).
// Sin dependencias de Deno: se prueba con Node.

export interface DailyForecast {
  time: string[];                 // 'YYYY-MM-DD'
  temperature_2m_min: number[];
  temperature_2m_max: number[];
  wind_gusts_10m_max?: number[];  // km/h
  weather_code?: number[];        // códigos WMO
  precipitation_probability_max?: number[];
  precipitation_sum?: number[];
  uv_index_max?: number[];
}

export type Severity = 'info' | 'low' | 'medium' | 'high' | 'critical';
export interface DerivedAlert {
  kind: 'frost' | 'extreme_temp' | 'heat_wave' | 'storm' | 'hail' | 'strong_wind' | 'temp_swing' | 'rain' | 'high_uv';
  severity: Severity;
  message: string;
  date: string;          // día al que refiere
  dedupeKey: string;     // evita notificar dos veces lo mismo
}

export const THRESHOLDS = {
  frostC: 2, hardFrostC: -2,
  extremeHeatC: 38, heatWaveC: 32, heatWaveDays: 3,
  gustMediumKmh: 60, gustHighKmh: 80,
  swingC: 10,
  horizonDays: 3,
  rainProbabilityPct: 35, uvHigh: 8,
};

const STORM_CODES = new Set([95, 96, 99]);
const HAIL_CODES = new Set([96, 99]);

export function deriveWeatherAlerts(d: DailyForecast, t = THRESHOLDS): DerivedAlert[] {
  const out: DerivedAlert[] = [];
  const n = Math.min(d.time.length, t.horizonDays);
  const has = (v: unknown) => typeof v === 'number' && Number.isFinite(v);

  for (let i = 0; i < n; i++) {
    const day = d.time[i], tmin = d.temperature_2m_min[i], tmax = d.temperature_2m_max[i];
    const gust = d.wind_gusts_10m_max?.[i], code = d.weather_code?.[i];
    const prob = d.precipitation_probability_max?.[i], rain = d.precipitation_sum?.[i], uv=d.uv_index_max?.[i];
    if(has(prob)&&prob>=t.rainProbabilityPct){
      out.push({kind:'rain',date:day,dedupeKey:`rain:${day}`,
        severity:has(rain)&&rain>=20?'medium':'info',
        message:`Posibilidad de lluvia el ${day}: ${Math.round(prob)}% de probabilidad máxima diaria${has(rain)?`, ${rain.toFixed(1)} mm estimados`:''}.`});
    }
    if(has(uv)&&uv>=t.uvHigh){
      out.push({kind:'high_uv',date:day,dedupeKey:`uv:${day}`,
        severity:'medium',message:`Índice UV elevado previsto el ${day}: ${uv.toFixed(1)}.`});
    }

    if (has(tmin) && tmin <= t.frostC) {
      out.push({ kind: 'frost', date: day, dedupeKey: `frost:${day}`,
        severity: tmin <= t.hardFrostC ? 'high' : 'medium',
        message: `Riesgo de helada el ${day}: mínima prevista de ${tmin.toFixed(1)} °C.` });
    }
    if (has(tmax) && tmax >= t.extremeHeatC) {
      out.push({ kind: 'extreme_temp', date: day, dedupeKey: `extreme:${day}`, severity: 'high',
        message: `Temperatura extrema el ${day}: máxima prevista de ${tmax.toFixed(1)} °C.` });
    }
    if (has(gust) && gust >= t.gustMediumKmh) {
      out.push({ kind: 'strong_wind', date: day, dedupeKey: `wind:${day}`,
        severity: gust >= t.gustHighKmh ? 'high' : 'medium',
        message: `Ráfagas de hasta ${Math.round(gust)} km/h previstas el ${day}.` });
    }
    if (has(code) && STORM_CODES.has(code as number)) {
      out.push({ kind: 'storm', date: day, dedupeKey: `storm:${day}`, severity: 'medium',
        message: `Tormenta eléctrica prevista el ${day}.` });
    }
    // Granizo: solo cuando el proveedor lo informa explícitamente (códigos 96/99).
    if (has(code) && HAIL_CODES.has(code as number)) {
      out.push({ kind: 'hail', date: day, dedupeKey: `hail:${day}`, severity: 'high',
        message: `Posible granizo el ${day} (informado por el proveedor).` });
    }
    if (i > 0 && has(tmax) && has(d.temperature_2m_max[i - 1])
        && Math.abs(tmax - d.temperature_2m_max[i - 1]) >= t.swingC) {
      out.push({ kind: 'temp_swing', date: day, dedupeKey: `swing:${day}`, severity: 'low',
        message: `Cambio brusco de temperatura el ${day}: máxima de ${tmax.toFixed(1)} °C frente a ${d.temperature_2m_max[i - 1].toFixed(1)} °C el día anterior.` });
    }
  }

  // Ola de calor: N días seguidos con máxima alta (se evalúa sobre todo el pronóstico disponible)
  let run = 0, start = 0;
  for (let i = 0; i < d.time.length; i++) {
    if (has(d.temperature_2m_max[i]) && d.temperature_2m_max[i] >= t.heatWaveC) {
      if (run === 0) start = i;
      run++;
      if (run === t.heatWaveDays) {
        out.push({ kind: 'heat_wave', date: d.time[start], dedupeKey: `heatwave:${d.time[start]}`, severity: 'high',
          message: `Ola de calor desde el ${d.time[start]}: ${t.heatWaveDays}+ días con máxima ≥ ${t.heatWaveC} °C.` });
      }
    } else run = 0;
  }
  return out;
}

// Condiciones estimadas del exterior: nunca se presentan como medición del ambiente de una planta.
export const WEATHER_DISCLAIMER =
  'Estimación del exterior para la ciudad configurada; no es una medición directa del ambiente de la planta.';

/** Consejos conservadores y opcionales, sin IA ni diagnóstico vegetal. */
export function preventiveAdvice(kind:DerivedAlert['kind']):string {
 const map:Record<DerivedAlert['kind'],string>={
  frost:'Considerá resguardar las macetas expuestas y revisar la temperatura del sitio.',
  extreme_temp:'Considerá sombra temporal, ventilación y revisar el estado del sustrato; no riegues sólo por el pronóstico.',
  heat_wave:'Preveé sombra y ventilación durante las horas más calurosas; verificá el riego según necesidad real.',
  storm:'Asegurá elementos sueltos y evitá manipular instalaciones eléctricas durante la tormenta.',
  hail:'Si es seguro hacerlo, considerá resguardar macetas y protegerlas del impacto.',
  strong_wind:'Revisá soportes, macetas y objetos que puedan volcarse; priorizá tu seguridad.',
  temp_swing:'Observá cómo evoluciona la planta y evitá cambios bruscos adicionales de ambiente.',
  rain:'Revisá drenaje y exposición. La probabilidad de lluvia no significa que haya llovido.',
  high_uv:'Considerá sombra temporal si observás estrés por exposición; evitá cambios repentinos.',
 };
 return map[kind];
}
