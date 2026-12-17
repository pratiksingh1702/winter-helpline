from wh_common.geo import encode_geohash, geohash_neighbors, haversine_km


def test_encode_geohash_ludhiana():
    gh5 = encode_geohash(30.9010, 75.8573, precision=5)
    gh7 = encode_geohash(30.9010, 75.8573, precision=7)
    assert len(gh5) == 5
    assert len(gh7) == 7
    assert gh7.startswith(gh5)


def test_geohash_neighbors_counts():
    gh5 = encode_geohash(30.9010, 75.8573, precision=5)
    ring1 = geohash_neighbors(gh5, rings=1)
    ring2 = geohash_neighbors(gh5, rings=2)
    assert gh5 in ring1
    assert len(ring1) == 9
    assert len(ring2) == 25
    assert set(ring1).issubset(set(ring2))


def test_haversine_km():
    # Same point -> 0
    assert haversine_km(30.9010, 75.8573, 30.9010, 75.8573) == 0.0
    # Roughly 2-3 km across Ludhiana
    dist = haversine_km(30.9010, 75.8573, 30.9120, 75.8750)
    assert 1.5 < dist < 3.5
