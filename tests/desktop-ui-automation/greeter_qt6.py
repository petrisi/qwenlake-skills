import sys
from PyQt6.QtWidgets import QApplication, QWidget, QVBoxLayout, QLineEdit, QPushButton, QLabel
app = QApplication(sys.argv); app.setApplicationName("greeter-qt6")
w = QWidget(); w.setWindowTitle("Greeter Qt6"); lay = QVBoxLayout(w)
e = QLineEdit(); e.setPlaceholderText("Name"); e.setAccessibleName("Name")
b = QPushButton("Greet"); l = QLabel("waiting")
b.clicked.connect(lambda: l.setText(f"Hello {e.text()}")); e.returnPressed.connect(b.click)
for x in (e, b, l): lay.addWidget(x)
w.show(); sys.exit(app.exec())
