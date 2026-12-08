/**
 * Address search through our backend (/geo/search, /geo/reverse).
 * The backend merges Geoapify + Photon, so provider keys never reach the app.
 */

/** Same shape as the backend GeoAddress contract. */
export interface GeocodedAddress {
  lat: number;
  lng: number;
  displayName: string;
  street?: string;
  houseNumber?: string;
  district?: string;
  city?: string;
  /** true = points to a building; false = street-level, ask the user to confirm on the map. */
  precise: boolean;
  source?: string;
}

export interface AddressSearchQuery {
  address: string;
  /** Kept for API compatibility; the backend restricts results to Almaty by bbox. */
  district?: string;
}

type ApiRequest = (url: string, opts?: object) => Promise<unknown>;

const RESULT_LIMIT = 8;

function unwrap<T>(raw: unknown): T {
  return ((raw as { data?: unknown })?.data ?? raw) as T;
}

function apiLang(locale: string): 'ru' | 'kk' | 'en' {
  return locale === 'kk' || locale === 'en' ? locale : 'ru';
}

function isValid(a: GeocodedAddress | null | undefined): a is GeocodedAddress {
  return !!a && Number.isFinite(a.lat) && Number.isFinite(a.lng) && !!a.displayName;
}

export function useGeocoder() {
  const geocoding = ref(false);
  const geocodeError = ref<'' | 'address_not_found' | 'geocode_failed'>('');
  const { locale } = useI18n();
  const api = useNuxtApp().$api as ApiRequest;

  let lastRequestId = 0;

  async function geocodeAddress(parts: AddressSearchQuery): Promise<GeocodedAddress[]> {
    const q = parts.address.trim();
    if (!q) {
      geocodeError.value = '';
      return [];
    }

    const requestId = ++lastRequestId;
    geocoding.value = true;
    geocodeError.value = '';

    try {
      const raw = await api('/geo/search', {
        method: 'GET',
        query: { q, limit: RESULT_LIMIT, lang: apiLang(locale.value) },
      });
      if (requestId !== lastRequestId) return [];
      const list = unwrap<GeocodedAddress[]>(raw);
      const mapped = (Array.isArray(list) ? list : []).filter(isValid);
      if (!mapped.length) geocodeError.value = 'address_not_found';
      return mapped;
    }
    catch {
      if (requestId === lastRequestId) geocodeError.value = 'geocode_failed';
      return [];
    }
    finally {
      if (requestId === lastRequestId) geocoding.value = false;
    }
  }

  /** Coordinates → address. Used by the map pin. Never throws. */
  async function reverseGeocode(lat: number, lng: number): Promise<GeocodedAddress | null> {
    try {
      const raw = await api('/geo/reverse', {
        method: 'GET',
        query: { lat, lng, lang: apiLang(locale.value) },
      });
      const r = unwrap<GeocodedAddress | null>(raw);
      return isValid(r) ? r : null;
    }
    catch {
      return null;
    }
  }

  return {
    geocoding,
    geocodeError,
    geocodeAddress,
    reverseGeocode,
  };
}
