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
