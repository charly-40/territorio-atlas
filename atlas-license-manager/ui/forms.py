import customtkinter as ctk
from core.license_manager import create_license

class NewLicenseForm(ctk.CTkToplevel):

    def __init__(self,parent,refresh):

        super().__init__(parent)

        self.refresh = refresh

        self.title("Nueva licencia")
        self.geometry("300x250")

        self.empresa = ctk.CTkEntry(self,placeholder_text="Empresa")
        self.empresa.pack(pady=10)

        self.expira = ctk.CTkEntry(self,placeholder_text="YYYY-MM-DD")
        self.expira.pack(pady=10)

        btn = ctk.CTkButton(self,text="Crear",command=self.create)
        btn.pack(pady=20)

    def create(self):

        empresa = self.empresa.get()
        expires = self.expira.get()

        create_license(empresa,expires)

        self.refresh()

        self.destroy()