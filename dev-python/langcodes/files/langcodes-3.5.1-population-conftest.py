"""Keep demographic examples independent of the installed CLDR revision."""

import pytest
from _pytest.doctest import DoctestItem


@pytest.fixture(autouse=True)
def fixed_population_examples(request, monkeypatch):
    if not isinstance(request.node, DoctestItem):
        return

    from language_data import population_data

    # These are the example dataset's values, not current population estimates.
    # Keep exact lookup, normalization, and script-sum assertions reproducible.
    monkeypatch.setattr(
        population_data,
        "LANGUAGE_SPEAKING_POPULATION",
        {
            "es": 493528077,
            "pt": 237496885,
            "es-BR": 76218,
            "pt-BR": 192661560,
        },
    )
    monkeypatch.setattr(
        population_data,
        "LANGUAGE_WRITING_POPULATION",
        {
            "zh": 1240841517,
            "zh-Hant": 36863340,
            "zh-Hans": 1203978177,
            "zh-Hant-HK": 6439733,
            "zh-Hans-HK": 338933,
            "zh-HK": 6778666,
        },
    )
