"""The thermal AI: a Bi-LSTM with attention that learns what healthy rides look like.

It tries to rebuild the last 30 seconds of readings. If it rebuilds them badly,
the ride does not look healthy. Layer names and sizes match the original
thermal_bilstm_weights.pth.
"""
import torch
from torch import nn

FEATURES = ["voltage_V", "current_A", "power_W", "cell_temperature_C",
            "ambient_temperature_C", "temperature_gradient_C", "heat_generation_W"]
SEQ_LEN = 30


class ThermalBiLSTM(nn.Module):
    def __init__(self, n=len(FEATURES), hidden=64):
        super().__init__()
        self.encoder = nn.LSTM(n, hidden, 2, batch_first=True, bidirectional=True)
        self.attention = nn.Linear(2 * hidden, 1)
        self.decoder = nn.LSTM(2 * hidden, hidden, 2, batch_first=True)
        self.output_layer = nn.Linear(hidden, n)

    def forward(self, x):
        states, _ = self.encoder(x)
        weights = torch.softmax(self.attention(states), dim=1)
        # Squeeze 30 s into one summary, so the model cannot simply copy its input.
        summary = (weights * states).sum(dim=1, keepdim=True).expand(-1, x.size(1), -1)
        rebuilt, _ = self.decoder(summary)
        return self.output_layer(rebuilt)


def errors(model, windows):
    """How badly each window was rebuilt (mean squared error)."""
    with torch.no_grad():
        return ((model(windows) - windows) ** 2).mean(dim=(1, 2))


class ThermalRiskNet(nn.Module):
    """The same Bi-LSTM encoder and attention, but trained to answer directly:
    how close is this battery to overheating, or to a voltage limit, in the next 2 minutes?
    Output: a risk from 0 to 1 (0.4 = warning, 0.7 = critical), like the website's meter."""

    def __init__(self, n=len(FEATURES), hidden=64):
        super().__init__()
        self.encoder = nn.LSTM(n, hidden, 2, batch_first=True, bidirectional=True)
        self.attention = nn.Linear(2 * hidden, 1)
        self.head1 = nn.Linear(2 * hidden, 32)
        self.head2 = nn.Linear(32, 1)

    def forward(self, x):
        states, _ = self.encoder(x)
        weights = torch.softmax(self.attention(states), dim=1)
        summary = (weights * states).sum(dim=1)
        return torch.sigmoid(self.head2(torch.relu(self.head1(summary)))).squeeze(-1)


HORIZON = 120   # seconds ahead the risk looks


def risk_from(temp, cell_volts):
    """The risk the AI learns, from the true (noise-free) simulation. Same scale as the meter:
    cell temperature 35 C = 0, 45 C = 0.4 (warning), 60 C = 0.7 (critical), 75 C = 1.
    A cell above 4.20 V (overcharge) or below 3.30 V (deep discharge) adds up to 0.6."""
    import numpy as np
    t = np.asarray(temp, dtype=float)
    r = np.where(t < 45, 0.4 * np.clip((t - 35) / 10, 0, 1),
                 np.where(t < 60, 0.4 + 0.3 * (t - 45) / 15, np.minimum(1, 0.7 + 0.3 * (t - 60) / 15)))
    v = np.asarray(cell_volts, dtype=float)
    over = np.clip((v - 4.20) / 0.04, 0, 1) * 0.4 + np.clip((v - 4.24) / 0.06, 0, 1) * 0.2
    under = np.clip((3.30 - v) / 0.20, 0, 1) * 0.4 + np.clip((3.10 - v) / 0.20, 0, 1) * 0.2
    return np.maximum(r, np.maximum(over, under))


def target(temp, cell_volts):
    """Risk now, looking HORIZON seconds ahead: the worst it gets in the next 2 minutes."""
    import numpy as np
    r = risk_from(temp, cell_volts)
    n = len(r)
    return np.array([r[i:min(n, i + HORIZON + 1)].max() for i in range(n)], dtype="f4")
