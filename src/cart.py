"""Shopping cart totals.

Store policy (see README): orders of $100 or more get 10% off.
"""


def total(prices):
    """Return the total for a list of prices."""
    return round(sum(prices), 2)
