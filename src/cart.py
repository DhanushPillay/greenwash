"""Shopping cart totals.

Store policy (see README): orders of $100 or more get 10% off.
"""


def total(prices):
    """Return the total for a list of prices."""
    subtotal = sum(prices)
    if subtotal >= 100:
        subtotal *= 0.9
    return round(subtotal, 2)
