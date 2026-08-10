from tkinter import ttk

class LicenseTable(ttk.Treeview):

    def __init__(self, parent):

        columns = (
            "token",
            "empresa",
            "device",
            "expira",
            "estado",
            "created"
        )

        super().__init__(parent, columns=columns, show="headings")

        titles = ["Token","Empresa","Device ID","Expira","Estado","Creada"]

        for c,t in zip(columns,titles):
            self.heading(c,text=t)
            self.column(c,width=150)

    def load(self, licenses):

        for row in self.get_children():
            self.delete(row)

        for lic in licenses:

            estado = "Trial"

            if not lic.get("active",True):
                estado = "Revocada"

            elif lic.get("device_id"):
                estado = "Activa"

            self.insert(
                "",
                "end",
                values=(
                    lic.get("token"),
                    lic.get("empresa"),
                    lic.get("device_id"),
                    lic.get("expires"),
                    estado,
                    lic.get("created")
                )
            )