try:
    from ._selected import SELECTED
except ImportError:
    SELECTED = {}


def add(left: int, right: int) -> int:
    return left + right


def selected_dependencies() -> dict[str, bool]:
    return dict(SELECTED)
