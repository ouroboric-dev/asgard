"""The component recipes and the layout classes of the token contract, in one file (recipes.css) that the reference and
the playground both read."""
import os
import re

# The one rule of recipes.css that is written for each step of the spacing scale: data-gap takes a step's number.
STEP_RULE = re.compile(r"^.*\bSTEP\b.*\n", re.M)


def css(steps=7):
    """The stylesheet for a spacing scale of `steps` steps. The scales the tools offer have seven."""
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "recipes.css"), encoding="utf-8") as fh:
        text = fh.read()
    return STEP_RULE.sub(lambda m: "".join(m.group(0).replace("STEP", str(i)) for i in range(1, steps + 1)), text)


def steps_named(text):
    """The highest step of the spacing scale that the stylesheet `text` names."""
    return max(int(n) for n in re.findall(r"var\(--space-([0-9]+)\)", text))
