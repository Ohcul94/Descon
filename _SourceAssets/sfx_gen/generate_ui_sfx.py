"""
Generador de SFX de UI para Descon — Estética oscura, táctil, sobria y orgánica
(inspirada en la sensación pesada/elegante de Path of Exile 2, con identidad propia sci-fi/gótica).

Diferencias clave respecto a versiones anteriores:
- CERO comb-filter reverb (nada de resonancia metálica / efecto "tarro").
- Reverb estéreo por convolución FFT con impulse response (IR) de ruido decorrelado filtrado.
- Texturas orgánicas (ruido rosa/marrón moldeado + transitorios cortos de fricción/encastre)
  en vez de senoidales huecas.

Salidas: WAV estéreo 44.1 kHz 16-bit PCM en E:/Descon/descon/Sonido/sfx/UI/
Requiere: numpy
"""
import os
import wave
import numpy as np

SR = 44100
OUT_DIR = r"E:\Descon\descon\Sonido\sfx\UI"
RNG = np.random.default_rng(73915)


# ─── Utilidades DSP limpias ──────────────────────────────────────────────────

def time_axis(duration_s: float) -> np.ndarray:
    return np.arange(int(SR * duration_s), dtype=np.float64) / SR


def env_ad(t: np.ndarray, attack_s: float, decay_s: float, shape: float = 1.0) -> np.ndarray:
    """Envolvente ataque suave + caída exponencial limpia."""
    a = np.clip(t / max(attack_s, 1e-5), 0.0, 1.0)
    atk = np.sin(0.5 * np.pi * a) ** 1.3
    dec = np.exp(-((np.maximum(t - attack_s, 0.0) / max(decay_s, 1e-5)) ** shape))
    return atk * dec


def pink_noise(n: int) -> np.ndarray:
    """Ruido rosa real (espectro -3 dB/oct) por FFT — muy natural y nada áspero."""
    white = RNG.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    scale = np.where(freqs > 0, 1.0 / np.sqrt(np.maximum(freqs, 20.0)), 0.0)
    out = np.fft.irfft(spec * scale, n=n)
    std = np.std(out)
    return out / std if std > 1e-9 else out


def brown_noise(n: int) -> np.ndarray:
    """Ruido marrón (-6 dB/oct) suave y grave."""
    white = RNG.standard_normal(n)
    spec = np.fft.rfft(white)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    scale = np.where(freqs > 0, 1.0 / np.maximum(freqs, 30.0), 0.0)
    out = np.fft.irfft(spec * scale, n=n)
    std = np.std(out)
    return out / std if std > 1e-9 else out


def fft_band_eq(x: np.ndarray, hp_hz: float = 0.0, lp_hz: float = 20000.0, slope: float = 2.0) -> np.ndarray:
    """Filtro Butterworth suave en dominio de frecuencia (fase cero, sin ringing metálico)."""
    n = len(x)
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    gain = np.ones_like(freqs)
    if hp_hz > 0:
        gain *= 1.0 / np.sqrt(1.0 + (hp_hz / np.maximum(freqs, 1e-3)) ** (2.0 * slope))
    if lp_hz < SR * 0.49:
        gain *= 1.0 / np.sqrt(1.0 + (freqs / max(lp_hz, 1.0)) ** (2.0 * slope))
    return np.fft.irfft(spec * gain, n=n)


def fft_bell(x: np.ndarray, center_hz: float, width_oct: float = 0.8, gain_db: float = 6.0) -> np.ndarray:
    """Ecualizador paramétrico suave tipo campana en FFT (para esculpir cuerpo/presencia sin tarro)."""
    n = len(x)
    spec = np.fft.rfft(x)
    freqs = np.fft.rfftfreq(n, 1.0 / SR)
    oct_dist = np.log2(np.maximum(freqs, 1.0) / max(center_hz, 1.0))
    bell = np.exp(-0.5 * (oct_dist / max(width_oct, 0.1)) ** 2)
    amp = 10.0 ** (gain_db / 20.0)
    gain = 1.0 + (amp - 1.0) * bell
    return np.fft.irfft(spec * gain, n=n)


def convolution_room_reverb(mono: np.ndarray, ir_ms: float = 240.0, wet: float = 0.16, lp_hz: float = 2800.0, hp_hz: float = 180.0, predelay_ms: float = 6.0) -> np.ndarray:
    """
    Reverb estéreo de estudio 100% libre de efecto tarro:
    IR generado con ruido decorrelado L/R + envolvente suave + EQ en frecuencia.
    """
    ir_len = int(SR * ir_ms / 1000.0)
    pd = int(SR * predelay_ms / 1000.0)
    t_ir = np.arange(ir_len, dtype=np.float64) / SR
    ir_env = np.exp(-t_ir / (ir_ms / 1000.0 * 0.24))
    # Fade-in muy corto en el IR para evitar chasquido artificial
    fi = min(int(SR * 0.008), ir_len)
    if fi > 0:
        ir_env[:fi] *= np.linspace(0.0, 1.0, fi) ** 1.5

    def make_ch():
        raw = RNG.standard_normal(ir_len) * ir_env
        raw = fft_band_eq(raw, hp_hz=hp_hz, lp_hz=lp_hz, slope=2.0)
        if pd > 0:
            raw = np.concatenate([np.zeros(pd), raw[:-pd]])
        norm = np.sqrt(np.sum(raw ** 2))
        return raw / norm if norm > 1e-9 else raw

    ir_l = make_ch()
    ir_r = make_ch()

    n_conv = len(mono) + ir_len - 1
    fft_n = 1 << (n_conv - 1).bit_length()
    spec_m = np.fft.rfft(mono, n=fft_n)
    rev_l = np.fft.irfft(spec_m * np.fft.rfft(ir_l, n=fft_n), n=fft_n)[:len(mono)]
    rev_r = np.fft.irfft(spec_m * np.fft.rfft(ir_r, n=fft_n), n=fft_n)[:len(mono)]

    dry_g = 1.0 - wet * 0.25
    out_l = mono * dry_g + rev_l * wet
    out_r = mono * dry_g + rev_r * wet
    return np.stack([out_l, out_r], axis=1)


def shift_add(dst: np.ndarray, src: np.ndarray, offset_s: float, gain: float = 1.0):
    i0 = int(SR * offset_s)
    if i0 >= len(dst) or i0 < 0:
        return
    n = min(len(src), len(dst) - i0)
    dst[i0:i0 + n] += src[:n] * gain


def apply_fade(stereo: np.ndarray, fade_in_ms: float = 1.5, fade_out_ms: float = 28.0) -> np.ndarray:
    n = stereo.shape[0]
    fi = min(int(SR * fade_in_ms / 1000.0), n // 2)
    fo = min(int(SR * fade_out_ms / 1000.0), n // 2)
    out = stereo.copy()
    if fi > 0:
        out[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
    if fo > 0:
        out[-fo:] *= (np.linspace(1.0, 0.0, fo) ** 1.6)[:, None]
    return out


def normalize_peak(stereo: np.ndarray, target_peak: float = 0.78) -> np.ndarray:
    pk = float(np.max(np.abs(stereo)))
    if pk > 1e-6:
        stereo = stereo * (target_peak / pk)
    return np.clip(stereo, -1.0, 1.0)


def save_wav(filename: str, stereo: np.ndarray):
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, filename)
    pcm = (stereo * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    dur_ms = stereo.shape[0] / SR * 1000.0
    rms = float(np.sqrt(np.mean(stereo ** 2)))
    pk = float(np.max(np.abs(stereo)))
    print(f"OK {filename:20s} | {dur_ms:5.0f} ms | peak={pk:.2f} | rms={rms:.3f}")


# ─── Capas orgánicas reutilizables ───────────────────────────────────────────

def layer_tactile_tap(dur_s: float, center_hz: float, body_hz: float, decay_s: float, crispness: float = 0.5) -> np.ndarray:
    """Toque seco y orgánico tipo piedra pulida / mecanismo de precisión (sin seno hueco ni tarro)."""
    t = time_axis(dur_s)
    n = len(t)
    # Transitorio muy corto (definición de menú)
    snap = fft_band_eq(pink_noise(n), hp_hz=center_hz * 0.55, lp_hz=center_hz * 2.2, slope=2.0)
    snap *= env_ad(t, 0.0012, max(0.0045, decay_s * 0.28), shape=1.2) * crispness

    # Cuerpo denso y sobrio (ruido marrón/rosa, nunca seno puro)
    body = fft_band_eq(brown_noise(n), hp_hz=max(70.0, body_hz * 0.45), lp_hz=body_hz * 2.4, slope=2.2)
    body = fft_bell(body, body_hz, width_oct=0.9, gain_db=4.0)
    body *= env_ad(t, 0.0022, decay_s, shape=1.05) * 0.85

    return snap + body


def layer_brush_slide(dur_s: float, hp_hz: float, lp_hz: float, atk_s: float, dec_s: float) -> np.ndarray:
    """Roce suave tipo cuero/metal mate deslizándose."""
    t = time_axis(dur_s)
    n = len(t)
    air = fft_band_eq(pink_noise(n), hp_hz=hp_hz, lp_hz=lp_hz, slope=2.0)
    return air * env_ad(t, atk_s, dec_s, shape=1.15)


# ─── Los 5 SFX de UI (estilo PoE 2, sobrio/oscuro/orgánico) ─────────────────

def make_ui_click() -> np.ndarray:
    """
    Click de botón / login:
    Corto, elegante, táctil y seco — como apretar un sello oscuro de piedra/metal mate.
    Sin nota musical, sin blip retro, sin eco de tarro.
    """
    t = time_axis(0.14)
    mono = np.zeros_like(t)

    # Toque principal sobrio
    tap = layer_tactile_tap(0.11, center_hz=2400.0, body_hz=260.0, decay_s=0.022, crispness=0.58)
    shift_add(mono, tap, 0.0, 1.0)

    # Micro-roce de liberación apenas perceptible (le da realismo táctil)
    micro = layer_brush_slide(0.055, hp_hz=900.0, lp_hz=3800.0, atk_s=0.003, dec_s=0.014)
    shift_add(mono, micro, 0.014, 0.16)

    mono = fft_band_eq(mono, hp_hz=85.0, lp_hz=6800.0, slope=2.0)
    stereo = convolution_room_reverb(mono, ir_ms=135.0, wet=0.14, lp_hz=2600.0, hp_hz=240.0, predelay_ms=4.0)
    return normalize_peak(apply_fade(stereo, 1.0, 26.0), 0.72)


def make_ui_equip() -> np.ndarray:
    """
    Equipar (inspirado en la sensación pesada/satisfactoria de equipar en PoE 2):
    Roce breve de cuero/metal mate → encastre firme doble con peso grave limpio → cola de sala seca.
    """
    t = time_axis(0.36)
    mono = np.zeros_like(t)

    # 1) Deslizamiento corto al entrar la pieza
    slide = layer_brush_slide(0.09, hp_hz=450.0, lp_hz=2600.0, atk_s=0.016, dec_s=0.032)
    shift_add(mono, slide, 0.0, 0.42)

    # 2) Pre-contacto seco (0.042 s)
    pre = layer_tactile_tap(0.09, center_hz=2100.0, body_hz=220.0, decay_s=0.020, crispness=0.55)
    shift_add(mono, pre, 0.042, 0.58)

    # 3) Encastre pesado principal (0.088 s)
    lock = layer_tactile_tap(0.19, center_hz=1550.0, body_hz=145.0, decay_s=0.048, crispness=0.45)
    shift_add(mono, lock, 0.088, 1.05)

    # 4) Micro-detalle metálico mate muy sutil (no campana, solo textura de hierro oscuro)
    grit = layer_brush_slide(0.07, hp_hz=2800.0, lp_hz=5600.0, atk_s=0.002, dec_s=0.018)
    shift_add(mono, grit, 0.088, 0.16)

    mono = fft_band_eq(mono, hp_hz=58.0, lp_hz=6500.0, slope=2.0)
    stereo = convolution_room_reverb(mono, ir_ms=220.0, wet=0.18, lp_hz=2400.0, hp_hz=200.0, predelay_ms=6.0)
    return normalize_peak(apply_fade(stereo, 1.5, 45.0), 0.84)


def make_ui_unequip() -> np.ndarray:
    """
    Desequipar: más liviano que equipar.
    Pequeño destrabe seco + roce suave de salida.
    """
    t = time_axis(0.28)
    mono = np.zeros_like(t)

    # Destrabe firme pero más agudo/liviano que equip
    unlatch = layer_tactile_tap(0.11, center_hz=2600.0, body_hz=230.0, decay_s=0.026, crispness=0.62)
    shift_add(mono, unlatch, 0.0, 0.78)

    # Roce suave de retiro
    lift = layer_brush_slide(0.14, hp_hz=550.0, lp_hz=3100.0, atk_s=0.012, dec_s=0.052)
    shift_add(mono, lift, 0.026, 0.50)

    # Segundo toquecito apagado al soltar
    settle = layer_tactile_tap(0.08, center_hz=1700.0, body_hz=190.0, decay_s=0.018, crispness=0.32)
    shift_add(mono, settle, 0.095, 0.34)

    mono = fft_band_eq(mono, hp_hz=72.0, lp_hz=6500.0, slope=2.0)
    stereo = convolution_room_reverb(mono, ir_ms=190.0, wet=0.16, lp_hz=2500.0, hp_hz=220.0, predelay_ms=5.0)
    return normalize_peak(apply_fade(stereo, 1.5, 40.0), 0.78)


def make_ui_buy_craft() -> np.ndarray:
    """
    Compra / Crafteo:
    Sello pesado sobrio + breve textura cálida/oscura (como forja o sello de moneda mate, no arcade).
    """
    t = time_axis(0.46)
    mono = np.zeros_like(t)

    stamp = layer_tactile_tap(0.18, center_hz=1800.0, body_hz=155.0, decay_s=0.044, crispness=0.52)
    shift_add(mono, stamp, 0.0, 0.92)

    clink_tex = layer_tactile_tap(0.12, center_hz=3200.0, body_hz=420.0, decay_s=0.026, crispness=0.70)
    shift_add(mono, clink_tex, 0.075, 0.45)

    # Armónico ultra apagado de bronce oscuro (muy breve, en segundo plano)
    tb = time_axis(0.32)
    bronze = (
        np.sin(2.0 * np.pi * 220.0 * tb) * 0.22 +
        np.sin(2.0 * np.pi * 329.63 * tb) * 0.14
    ) * env_ad(tb, 0.012, 0.095, shape=1.2)
    bronze = fft_band_eq(bronze, hp_hz=140.0, lp_hz=1200.0, slope=2.0)
    shift_add(mono, bronze, 0.065, 0.55)

    mono = fft_band_eq(mono, hp_hz=60.0, lp_hz=6800.0, slope=2.0)
    stereo = convolution_room_reverb(mono, ir_ms=280.0, wet=0.22, lp_hz=2600.0, hp_hz=200.0, predelay_ms=7.0)
    return normalize_peak(apply_fade(stereo, 1.5, 60.0), 0.82)


def make_ui_error() -> np.ndarray:
    """
    Error / denegado:
    Dos golpes secos y sordos de advertencia (graves, apagados, sobrios), cero chiptune.
    """
    t = time_axis(0.36)
    mono = np.zeros_like(t)

    thud1 = layer_tactile_tap(0.14, center_hz=620.0, body_hz=125.0, decay_s=0.036, crispness=0.35)
    thud2 = layer_tactile_tap(0.18, center_hz=510.0, body_hz=105.0, decay_s=0.052, crispness=0.30)
    shift_add(mono, thud1, 0.0, 0.85)
    shift_add(mono, thud2, 0.115, 1.00)

    mono = fft_band_eq(mono, hp_hz=52.0, lp_hz=2400.0, slope=2.2)
    stereo = convolution_room_reverb(mono, ir_ms=190.0, wet=0.17, lp_hz=1800.0, hp_hz=180.0, predelay_ms=5.0)
    return normalize_peak(apply_fade(stereo, 1.5, 45.0), 0.80)


def main():
    save_wav("ui_click.wav", make_ui_click())
    save_wav("ui_equip.wav", make_ui_equip())
    save_wav("ui_unequip.wav", make_ui_unequip())
    save_wav("ui_buy_craft.wav", make_ui_buy_craft())
    save_wav("ui_error.wav", make_ui_error())
    print("Listo! SFX orgánicos estilo PoE 2 generados en:", OUT_DIR)


if __name__ == "__main__":
    main()
