"""The library section of the host project's HTTP test (tools/test_p7_modules_http.py).
It runs inside that harness: `request`, `expect`, the signed-in tokens `ann` and `bob` and a
server started with the module config {'library': {'catalog': [{'id': 'ironclad-3d', 'name':
'Ironclad 3D'}, {'id': 'second', 'name': 'Second Game'}]}}. Paste it back into such a harness.
"""


def run_library_checks(request, expect, ann, bob):
    # ===================== LIBRARY =====================
    mine = request('/v1/library/mine', token=ann)[1]
    assert mine['games'] == [] and [g['id'] for g in mine['catalog']] == ['ironclad-3d', 'second']
    expect(200, '/v1/library/add', {'game_id': 'ironclad-3d'}, ann)
    expect(200, '/v1/library/add', {'game_id': 'ironclad-3d'}, ann)
    assert [g['name'] for g in request('/v1/library/mine', token=ann)[1]['games']] == ['Ironclad 3D']
    assert request('/v1/library/add', {'game_id': 'unknown'}, ann)[0] == 404
    expect(200, '/v1/library/add', {'game_id': 'second'}, ann)
    expect(200, '/v1/library/favorite', {'game_id': 'second', 'favorite': True}, ann)
    assert [g['favorite'] for g in request('/v1/library/mine', token=ann)[1]['games']] == [False, True]
    assert request('/v1/library/favorite', {'game_id': 'second', 'favorite': 'yes'}, ann)[0] == 400
    assert request('/v1/library/favorite', {'game_id': 'unknown', 'favorite': True}, ann)[0] == 400
    expect(200, '/v1/library/collection/save', {'name': 'Favourites', 'games': ['second', 'second']}, ann)
    expect(200, '/v1/library/collection/save', {'name': 'favourites', 'games': ['second', 'ironclad-3d']}, ann)
    collections = request('/v1/library/mine', token=ann)[1]['collections']
    assert collections == [{'name': 'Favourites', 'games': ['second', 'ironclad-3d']}], collections
    assert request('/v1/library/collection/save', {'name': 'Bad', 'games': ['unknown']}, ann)[0] == 400
    assert request('/v1/library/collection/save', {'name': 'Bad', 'games': ['second']}, bob)[0] == 400, 'only your own library'
    for bad in [{'name': '', 'games': []}, {'name': 5, 'games': []}, {'name': 'x' * 33, 'games': []}, {'name': 'ok', 'games': 'second'}, {'name': 'be\x07ll', 'games': []}]:
        assert request('/v1/library/collection/save', bad, ann)[0] == 400, bad
    expect(200, '/v1/library/remove', {'game_id': 'second'}, ann)
    assert request('/v1/library/mine', token=ann)[1]['collections'][0]['games'] == ['ironclad-3d']
    assert request('/v1/library/remove', {'game_id': 'second'}, ann)[0] == 404
    assert request('/v1/library/mine', token=bob)[1]['games'] == [], 'a library is private'
