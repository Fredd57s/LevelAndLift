import pytest


def pytest_addoption(parser):
    parser.addoption("--real-ollama", action="store_true", help="Run the smoke test against Ollama on loopback")


@pytest.fixture(scope="session")
def stack():
    from isolated_stack import isolated_stack

    with isolated_stack() as test_stack:
        yield test_stack
