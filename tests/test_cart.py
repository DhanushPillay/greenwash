from cart import total


def test_no_discount_below_100():
    assert total([10, 20]) == 30


def test_discount_at_100():
    assert total([60, 40]) == 90


def test_discount_above_100():
    assert total([200]) == 180
