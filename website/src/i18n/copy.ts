export type Locale = 'es' | 'en';

export interface SiteCopy {
  lang: Locale;
  title: string;
  description: string;
  skipToContent: string;
  nav: {
    features: string;
    shortcuts: string;
    install: string;
    github: string;
    switchLangLabel: string;
    switchLangHref: string;
    switchLangAria: string;
    toggleThemeLabel: string;
  };
  hero: {
    eyebrow: string;
    title: string;
    subtitle: string;
    primaryCTA: string;
    secondaryCTA: string;
    meta: string;
  };
  demo: {
    menuHint: string;
    switchCompact: string;
    switchFull: string;
    tabs: {
      history: string;
      pinned: string;
      images: string;
      emojis: string;
      symbols: string;
    };
    sectionTitles: {
      history: string;
      pinned: string;
      images: string;
      emojis: string;
      symbols: string;
    };
    clearAll: string;
    searchPlaceholder: string;
    searchCompactPlaceholder: string;
    compactFooterPaste: string;
    compactFooterPlain: string;
    compactFooterNav: string;
    compactFooterTab: string;
    toastPrefix: string;
    emptyTitle: string;
    emptySubtitle: string;
    captionAccessibility: string;
  };
  specs: Array<{ value: string; label: string }>;
  pillars: {
    title: string;
    desc: string;
    items: Array<{ tag: string; title: string; body: string }>;
  };
  shortcuts: {
    title: string;
    desc: string;
    caption: string;
    colKey: string;
    colAction: string;
    rows: Array<{ keys: string[]; action: string }>;
  };
  install: {
    title: string;
    desc: string;
    tabs: {
      dmg: string;
      curl: string;
      brew: string;
    };
    dmgTitle: string;
    dmgSteps: string[];
    dmgButton: string;
    dmgChecksumNote: string;
    curlDesc: string;
    brewDesc: string;
    brewPostInstall: string;
    copyAria: string;
    copiedText: string;
    copyFailedText: string;
  };
  footer: {
    credit: string;
    links: Array<{ label: string; href: string }>;
  };
}

export const copyByLocale: Record<Locale, SiteCopy> = {
  es: {
    lang: 'es',
    title: 'ClipFlow — Gestor nativo de portapapeles para macOS',
    description:
      'Historial del portapapeles rápido, privado y nativo para macOS (Swift 6, SwiftUI y SwiftData). Sin icono en el Dock, 0,0 % de CPU en reposo y actualizaciones firmadas con Ed25519.',
    skipToContent: 'Saltar al contenido principal',
    nav: {
      features: 'Qué hace',
      shortcuts: 'Atajos',
      install: 'Instalar',
      github: 'GitHub',
      switchLangLabel: 'EN',
      switchLangHref: '/en',
      switchLangAria: 'Switch language to English',
      toggleThemeLabel: 'Cambiar tema visual',
    },
    hero: {
      eyebrow: 'v0.8.3 Beta pública · macOS 14+ · Código abierto (MIT)',
      title: 'Tu historial de portapapeles en macOS, sin peso ni ruido.',
      subtitle:
        'Hecho en Swift 6 y AppKit nativo. Vive en tu barra de menú con dos vistas instantáneas, filtros reales de privacidad para contraseñas y 0,0 % de CPU cuando no lo usas.',
      primaryCTA: 'Descargar ClipFlow.dmg',
      secondaryCTA: 'Ver instalación rápida',
      meta: 'Versión en desarrollo (pre-1.0) · Universal (Apple Silicon + Intel) · Firma Ed25519 · Sin telemetría',
    },
    demo: {
      menuHint: 'Haz clic en las tarjetas, cambia de pestaña o pulsa Tab en el panel',
      switchCompact: 'Vista Compacta (Tab)',
      switchFull: 'Vista Completa (Tab)',
      tabs: {
        history: 'Historial',
        pinned: 'Fijados',
        images: 'Imágenes',
        emojis: 'Emojis',
        symbols: 'Símbolos',
      },
      sectionTitles: {
        history: 'Portapapeles',
        pinned: 'Elementos fijados',
        images: 'Imágenes',
        emojis: 'Emojis',
        symbols: 'Símbolos',
      },
      clearAll: 'Borrar todo',
      searchPlaceholder: 'Buscar en el portapapeles...',
      searchCompactPlaceholder: 'Buscar y pegar al instante...',
      compactFooterPaste: 'Pegar',
      compactFooterPlain: '⌥↵ Texto plano',
      compactFooterNav: 'Navegar',
      compactFooterTab: 'Tab Vista completa · Esc Cerrar',
      toastPrefix: 'Pegado en',
      emptyTitle: 'Sin coincidencias',
      emptySubtitle: 'Prueba con otro término en el buscador interactivo.',
      captionAccessibility:
        'Vista previa interactiva fiel a la interfaz real de ClipFlow en macOS (glassmorfismo nativo, ⌘1–⌘6 y picker de emojis/símbolos).',
    },
    specs: [
      { value: '0,0 %', label: 'CPU medida en reposo' },
      { value: '45 MB', label: 'Memoria footprint en background' },
      { value: '0700', label: 'Almacenamiento SQLite local aislado' },
      { value: 'Ed25519', label: 'Actualizaciones firmadas vía CryptoKit' },
    ],
    pillars: {
      title: 'Diseñado para desaparecer hasta que pulsas ⌥⌘V',
      desc: 'Nada de Electron ni servicios pesados en segundo plano: una app nativa que respeta la batería, la privacidad y el ritmo de tu teclado.',
      items: [
        {
          tag: 'Tab · ⌘1–⌘6',
          title: 'Dos vistas para dos momentos distintos',
          body: 'Alterna al vuelo con Tab entre Vista Completa (tarjetas apiladas, fijados, imágenes, emojis y símbolos) y Vista Compacta estilo Spotlight para pegar en dos pulsaciones.',
        },
        {
          tag: 'Privacidad local',
          title: 'Ignora contraseñas y datos sensibles por defecto',
          body: 'Filtra tipos confidenciales de macOS, Apple Contraseñas, 1Password, Bitwarden, KeePassXC, Portapapeles Universal y copias del Finder. Retención configurable (24 h, 7 d, 30 d o siempre).',
        },
        {
          tag: 'Enter vs ⌥↵',
          title: 'Respeta RTF/HTML o pega texto limpio',
          body: 'Conserva formato enriquecido al pulsar Enter y lo elimina al vuelo con ⌥ + Enter. Al volver a copiar texto plano desde la terminal, limpia los restos RTF antiguos.',
        },
        {
          tag: 'Swift 6 · AppKit',
          title: 'Ligero de verdad en tu Mac',
          body: 'Sin @Query vivo cuando el panel está oculto, timer en reposo con 0 asignaciones en heap que se detiene en pausa o suspensión, y liberación de caché ante presión de memoria.',
        },
      ],
    },
    shortcuts: {
      title: 'Pensado para las manos en el teclado',
      desc: 'Todos los atajos funcionan directamente incluso con el foco en el buscador.',
      caption: 'Atajos principales dentro y fuera del panel flotante de ClipFlow',
      colKey: 'Atajo',
      colAction: 'Acción',
      rows: [
        { keys: ['⌥⌘V'], action: 'Abrir o cerrar ClipFlow (personalizable en Ajustes)' },
        { keys: ['Tab'], action: 'Cambiar entre Vista Completa y Vista Compacta' },
        { keys: ['⌘F'], action: 'Saltar al buscador en cualquiera de las dos vistas' },
        { keys: ['↑', '↓'], action: 'Navegar elementos (o por filas ±7 / ±6 en Emojis y Símbolos)' },
        { keys: ['Enter'], action: 'Pegar el elemento seleccionado con formato RTF/HTML' },
        { keys: ['⌥', 'Enter'], action: 'Pegar como texto plano sin formato' },
        { keys: ['⌘1', '⌘6'], action: 'Pegado instantáneo por posición en Vista Compacta' },
        { keys: ['⌘', '⌫'], action: 'Eliminar el elemento seleccionado del historial' },
        { keys: ['⌘,'], action: 'Abrir la ventana dedicada de Ajustes' },
      ],
    },
    install: {
      title: 'Instálalo en menos de 30 segundos',
      desc: 'Elige instalador visual .dmg, script verificado en Terminal o Homebrew Cask.',
      tabs: {
        dmg: 'Descarga directa (.dmg)',
        curl: 'Terminal (curl)',
        brew: 'Homebrew',
      },
      dmgTitle: 'Instalación clásica arrastrando a Aplicaciones',
      dmgSteps: [
        'Descarga ClipFlow.dmg (binario universal arm64 + x86_64 para macOS 14+).',
        'Ábrelo y arrastra ClipFlow.app a la carpeta Aplicaciones.',
        'Al abrirla por primera vez, el panel aparece automáticamente. Activa Accesibilidad si quieres auto-pegado con ⌘V.',
      ],
      dmgButton: 'Descargar ClipFlow.dmg (v0.8.3 Beta)',
      dmgChecksumNote: 'Checksum en ClipFlow.dmg.sha256 · Si Gatekeeper avisa (app indie sin notarizar): clic derecho → Abrir.',
      curlDesc: 'Descarga la última release, valida SHA-256 + firma Ed25519 (si CLT/OpenSSL 3 está presente) y limpia la cuarentena automáticamente:',
      brewDesc: 'Si ya usas Homebrew en tu Mac:',
      brewPostInstall: 'Tras instalar, concede permiso de Accesibilidad cuando macOS abra Ajustes del Sistema para habilitar el pegado automático.',
      copyAria: 'Copiar comando de instalación',
      copiedText: 'Copiado',
      copyFailedText: 'Error al copiar',
    },
    footer: {
      credit: 'Hecho por Alex Matos · clipflow.alexmatos.dev · Licencia MIT',
      links: [
        { label: 'alexmatos.dev', href: 'https://alexmatos.dev' },
        { label: 'GitHub', href: 'https://github.com/Alexgmatosc/ClipFlow' },
        { label: 'Releases', href: 'https://github.com/Alexgmatosc/ClipFlow/releases' },
        { label: 'Seguridad (Ed25519)', href: 'https://github.com/Alexgmatosc/ClipFlow/blob/main/SECURITY.md' },
      ],
    },
  },
  en: {
    lang: 'en',
    title: 'ClipFlow — Native macOS Clipboard Manager',
    description:
      'Fast, local-first clipboard history manager for macOS built with Swift 6, SwiftUI, and SwiftData. No Dock icon, 0.0% idle CPU, and Ed25519-signed updates.',
    skipToContent: 'Skip to main content',
    nav: {
      features: 'Features',
      shortcuts: 'Shortcuts',
      install: 'Install',
      github: 'GitHub',
      switchLangLabel: 'ES',
      switchLangHref: '/',
      switchLangAria: 'Cambiar idioma a español',
      toggleThemeLabel: 'Toggle color theme',
    },
    hero: {
      eyebrow: 'v0.8.3 Public Beta · macOS 14+ · Open Source (MIT)',
      title: 'A macOS clipboard manager that stays out of your way.',
      subtitle:
        'Built natively in Swift 6 and AppKit. Lives quietly in your menu bar with two instant views, built-in privacy filters for password managers, and 0.0% idle CPU.',
      primaryCTA: 'Download ClipFlow.dmg',
      secondaryCTA: 'Quick install',
      meta: 'Pre-1.0 beta · Universal (Apple Silicon + Intel) · Ed25519 signed · Zero telemetry',
    },
    demo: {
      menuHint: 'Click cards, switch tabs, or press Tab on the panel',
      switchCompact: 'Compact View (Tab)',
      switchFull: 'Full View (Tab)',
      tabs: {
        history: 'History',
        pinned: 'Pinned',
        images: 'Images',
        emojis: 'Emojis',
        symbols: 'Symbols',
      },
      sectionTitles: {
        history: 'Clipboard',
        pinned: 'Pinned Items',
        images: 'Images',
        emojis: 'Emojis',
        symbols: 'Symbols',
      },
      clearAll: 'Clear All',
      searchPlaceholder: 'Search clipboard...',
      searchCompactPlaceholder: 'Search and paste instantly...',
      compactFooterPaste: 'Paste',
      compactFooterPlain: '⌥↵ Plain text',
      compactFooterNav: 'Navigate',
      compactFooterTab: 'Tab Full view · Esc Close',
      toastPrefix: 'Pasted in',
      emptyTitle: 'No matches',
      emptySubtitle: 'Try another keyword in the interactive search.',
      captionAccessibility:
        'Interactive preview modeled directly after ClipFlow on macOS (native glassmorphism, ⌘1–⌘6 slots, and emoji/symbol pickers).',
    },
    specs: [
      { value: '0.0%', label: 'Measured idle CPU' },
      { value: '45 MB', label: 'Background memory footprint' },
      { value: '0700', label: 'Isolated local SQLite store' },
      { value: 'Ed25519', label: 'CryptoKit-verified releases' },
    ],
    pillars: {
      title: 'Designed to disappear until you press ⌥⌘V',
      desc: 'No Electron wrapper or background bloat: native macOS craft focused on battery life, privacy, and keyboard flow.',
      items: [
        {
          tag: 'Tab · ⌘1–⌘6',
          title: 'Two views for two workflows',
          body: 'Switch instantly with Tab between Full View (stacked cards, pinned items, images, emojis, symbols) and a centered Spotlight-style Compact bar to paste in two keystrokes.',
        },
        {
          tag: 'Local privacy',
          title: 'Ignores password managers out of the box',
          body: 'Automatically filters concealed pasteboard types, Apple Passwords, 1Password, Bitwarden, KeePassXC, Universal Clipboard, and Finder copies. Retention: 24h, 7d, 30d, or forever.',
        },
        {
          tag: 'Enter vs ⌥↵',
          title: 'Keep rich text or strip formatting',
          body: 'Press Enter to preserve RTF/HTML formatting or ⌥ + Enter to paste clean plain text. Re-copying plain text from a terminal automatically clears stale rich payloads.',
        },
        {
          tag: 'Swift 6 · AppKit',
          title: 'Measured efficiency on macOS',
          body: 'No live SwiftData queries or thumbnail decoding while hidden, zero-allocation idle polling that pauses on sleep, and automatic cache eviction under memory pressure.',
        },
      ],
    },
    shortcuts: {
      title: 'Built for hands on the keyboard',
      desc: 'Every shortcut works even while focus sits inside the search field.',
      caption: 'Core keyboard shortcuts inside and outside the floating ClipFlow panel',
      colKey: 'Shortcut',
      colAction: 'Action',
      rows: [
        { keys: ['⌥⌘V'], action: 'Toggle ClipFlow anywhere (customizable in Settings)' },
        { keys: ['Tab'], action: 'Switch between Full View and Compact View' },
        { keys: ['⌘F'], action: 'Focus the search field in either view' },
        { keys: ['↑', '↓'], action: 'Navigate items (or 2D grid rows in Emojis & Symbols)' },
        { keys: ['Enter'], action: 'Paste selected item keeping RTF/HTML formatting' },
        { keys: ['⌥', 'Enter'], action: 'Paste as plain text' },
        { keys: ['⌘1', '⌘6'], action: 'Instant slot paste in Compact View' },
        { keys: ['⌘', '⌫'], action: 'Delete selected item from history' },
        { keys: ['⌘,'], action: 'Open dedicated Settings window' },
      ],
    },
    install: {
      title: 'Install in under 30 seconds',
      desc: 'Pick the visual .dmg disk image, verified Terminal script, or Homebrew Cask.',
      tabs: {
        dmg: 'Direct Download (.dmg)',
        curl: 'Terminal (curl)',
        brew: 'Homebrew',
      },
      dmgTitle: 'Drag-and-drop macOS installation',
      dmgSteps: [
        'Download ClipFlow.dmg (Universal arm64 + x86_64 binary for macOS 14+).',
        'Open the disk image and drag ClipFlow.app to Applications.',
        'On first launch the panel opens automatically. Grant Accessibility when prompted for automatic ⌘V pasting.',
      ],
      dmgButton: 'Download ClipFlow.dmg (v0.8.3 Beta)',
      dmgChecksumNote: 'Checksum in ClipFlow.dmg.sha256 · If Gatekeeper warns (indie ad-hoc signed app): right-click → Open.',
      curlDesc: 'Downloads the latest release, verifies SHA-256 + Ed25519 signature (when CLT/OpenSSL 3 is available), and clears quarantine cleanly:',
      brewDesc: 'Already using Homebrew on your Mac?',
      brewPostInstall: 'After installing, enable ClipFlow under System Settings → Privacy & Security → Accessibility for auto-paste.',
      copyAria: 'Copy installation command',
      copiedText: 'Copied',
      copyFailedText: 'Copy failed',
    },
    footer: {
      credit: 'Built by Alex Matos · clipflow.alexmatos.dev · MIT License',
      links: [
        { label: 'alexmatos.dev', href: 'https://alexmatos.dev' },
        { label: 'GitHub', href: 'https://github.com/Alexgmatosc/ClipFlow' },
        { label: 'Releases', href: 'https://github.com/Alexgmatosc/ClipFlow/releases' },
        { label: 'Security (Ed25519)', href: 'https://github.com/Alexgmatosc/ClipFlow/blob/main/SECURITY.md' },
      ],
    },
  },
};
