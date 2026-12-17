"""Geohash encoding, neighbor lookup, and haversine distance."""

import math

_BASE32 = "0123456789bcdefghjkmnpqrstuvwxyz"
_BASE32_MAP = {c: i for i, c in enumerate(_BASE32)}


def encode_geohash(lat: float, lon: float, precision: int = 5) -> str:
    """Encode (lat, lon) to a geohash string of given precision."""
    if not (-90.0 <= lat <= 90.0) or not (-180.0 <= lon <= 180.0):
        raise ValueError("Invalid latitude or longitude")
    lat_interval = [-90.0, 90.0]
    lon_interval = [-180.0, 180.0]
    geohash = []
    is_even = True
    bit = 0
    ch = 0
    bits = [16, 8, 4, 2, 1]

    while len(geohash) < precision:
        if is_even:
            mid = (lon_interval[0] + lon_interval[1]) / 2.0
            if lon >= mid:
                ch |= bits[bit]
                lon_interval[0] = mid
            else:
                lon_interval[1] = mid
        else:
            mid = (lat_interval[0] + lat_interval[1]) / 2.0
            if lat >= mid:
                ch |= bits[bit]
                lat_interval[0] = mid
            else:
                lat_interval[1] = mid
        is_even = not is_even
        if bit < 4:
            bit += 1
        else:
            geohash.append(_BASE32[ch])
            bit = 0
            ch = 0
    return "".join(geohash)


def decode_geohash_bbox(geohash: str) -> tuple[float, float, float, float]:
    """Return (min_lat, max_lat, min_lon, max_lon) for a geohash."""
    lat_interval = [-90.0, 90.0]
    lon_interval = [-180.0, 180.0]
    is_even = True
    for c in geohash:
        cd = _BASE32_MAP[c]
        for mask in (16, 8, 4, 2, 1):
            if is_even:
                mid = (lon_interval[0] + lon_interval[1]) / 2.0
                if cd & mask:
                    lon_interval[0] = mid
                else:
                    lon_interval[1] = mid
            else:
                mid = (lat_interval[0] + lat_interval[1]) / 2.0
                if cd & mask:
                    lat_interval[0] = mid
                else:
                    lat_interval[1] = mid
            is_even = not is_even
    return lat_interval[0], lat_interval[1], lon_interval[0], lon_interval[1]


def geohash_neighbors(geohash: str, rings: int = 1) -> list[str]:
    """Return the geohash plus surrounding ring cells (rings=1 => 9 cells, rings=2 => 25 cells)."""
    min_lat, max_lat, min_lon, max_lon = decode_geohash_bbox(geohash)
    center_lat = (min_lat + max_lat) / 2.0
    center_lon = (min_lon + max_lon) / 2.0
    d_lat = max_lat - min_lat
    d_lon = max_lon - min_lon
    precision = len(geohash)

    seen: list[str] = []
    seen_set: set[str] = set()
    for dy in range(-rings, rings + 1):
        for dx in range(-rings, rings + 1):
            lat = max(-89.999999, min(89.999999, center_lat + dy * d_lat))
            lon = ((center_lon + dx * d_lon + 180.0) % 360.0) - 180.0
            cell = encode_geohash(lat, lon, precision)
            if cell not in seen_set:
                seen_set.add(cell)
                seen.append(cell)
    return seen


def haversine_km(lat1: float, lon1: float, lat2: float, lon2: float) -> float:
    """Great-circle distance in kilometers between two WGS84 points."""
    r = 6371.0
    phi1 = math.radians(lat1)
    phi2 = math.radians(lat2)
    dphi = math.radians(lat2 - lat1)
    dlambda = math.radians(lon2 - lon1)
    a = math.sin(dphi / 2.0) ** 2 + math.cos(phi1) * math.cos(phi2) * math.sin(dlambda / 2.0) ** 2
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(1.0 - a))
