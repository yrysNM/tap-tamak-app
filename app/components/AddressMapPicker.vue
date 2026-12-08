<script setup lang="ts">
import { LCircle, LMap, LMarker, LTileLayer } from "@vue-leaflet/vue-leaflet";
import type { GeocodedAddress } from "~/composables/useGeocoder";

/**
 * Tap / drag the pin to choose the exact delivery point.
 * Emits the reverse-geocoded address; if reverse lookup finds nothing,
 * emits a coordinate-only label so ordering is never blocked.
 */
const props = withDefaults(
    defineProps<{
        initial?: { lat: number; lng: number } | null;
        deliveryCenter: { lat: number; lng: number };
        deliveryRadiusKm: number;
    }>(),
    { initial: null },
);

const emit = defineEmits<{
    (e: "confirm", value: GeocodedAddress): void;
    (e: "close"): void;
}>();

const { t } = useI18n();
const { reverseGeocode } = useGeocoder();

const point = ref<{ lat: number; lng: number }>(
    props.initial ? { ...props.initial } : { ...props.deliveryCenter },
);
const center = ref<[number, number]>([point.value.lat, point.value.lng]);
const zoom = ref(props.initial ? 17 : 14);
const resolved = ref<GeocodedAddress | null>(null);
const resolving = ref(false);
let reqId = 0;

async function resolvePoint(): Promise<void> {
    const id = ++reqId;
    resolving.value = true;
    const r = await reverseGeocode(point.value.lat, point.value.lng);
    if (id !== reqId) return;
    resolved.value = r;
    resolving.value = false;
}

function setPoint(lat: number, lng: number): void {
    point.value = { lat, lng };
    void resolvePoint();
}

function onMapClick(event: { latlng?: { lat: number; lng: number } }): void {
    if (!event.latlng) return;
    setPoint(event.latlng.lat, event.latlng.lng);
}

function onMarkerMoved(latlng: { lat: number; lng: number }): void {
    setPoint(latlng.lat, latlng.lng);
}

const label = computed(() => {
    if (resolving.value) return t("l_Address_verifying");
    if (resolved.value) return resolved.value.displayName;
    return t("l_Map_point_coords", {
        lat: point.value.lat.toFixed(5),
        lng: point.value.lng.toFixed(5),
    });
});

function confirm(): void {
    const base = resolved.value;
    emit("confirm", {
        lat: point.value.lat,
        lng: point.value.lng,
        displayName: base?.displayName ?? label.value,
        street: base?.street,
        houseNumber: base?.houseNumber,
        district: base?.district,
        city: base?.city,
        precise: true,
        source: "map",
    });
}

onMounted(() => {
    void resolvePoint();
});
</script>

<template>
    <div class="rounded-[16px] border border-[#d4d4d4] bg-white p-3">
        <div class="flex items-center justify-between gap-2">
            <p class="text-[12px] leading-snug text-[#555555]">{{ t("l_Pick_on_map_hint") }}</p>
            <button type="button" class="shrink-0 text-[12px] font-semibold text-caption" @click="emit('close')">
                {{ t("l_Cancel") }}
            </button>
        </div>
        <ClientOnly>
            <div class="mt-2 h-[260px] overflow-hidden rounded-[14px] border border-black/10">
                <LMap v-model:zoom="zoom" :center="center" class="h-full w-full"
                    :options="{ zoomControl: true }" @click="onMapClick">
                    <LTileLayer url="https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png" layer-type="base"
                        name="OpenStreetMap" />
                    <LCircle :lat-lng="[deliveryCenter.lat, deliveryCenter.lng]" :radius="deliveryRadiusKm * 1000"
                        :weight="1" color="#5e7d1a" :fill-opacity="0.06" />
                    <LMarker :lat-lng="[point.lat, point.lng]" draggable
                        @update:lat-lng="onMarkerMoved" />
                </LMap>
            </div>
        </ClientOnly>
        <p class="mt-2 text-[12px] font-medium leading-snug text-body">{{ label }}</p>
        <button type="button" :disabled="resolving"
            class="mt-2 w-full rounded-[14px] bg-primary px-4 py-2.5 text-[13px] font-semibold text-white disabled:opacity-60"
            @click="confirm">
            {{ t("l_Confirm_map_point") }}
        </button>
    </div>
</template>
