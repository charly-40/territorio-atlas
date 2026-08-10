import customtkinter as ctk
from ui.license_table import LicenseTable
from ui.forms import NewLicenseForm
from core.storage import get_licenses
from core.license_manager import revoke,activate

class MainWindow(ctk.CTk):

    def __init__(self):

        super().__init__()

        self.title("Atlas License Manager")
        self.geometry("1300x700")

        self.grid_columnconfigure(1,weight=1)
        self.grid_rowconfigure(0,weight=1)

        self.sidebar()
        self.table_area()
        self.actions()

        self.refresh()

    def sidebar(self):

        frame = ctk.CTkFrame(self,width=180)
        frame.grid(row=0,column=0,sticky="ns")

        items = ["Dashboard","Licencias","Generador","Sincronizar","Configuración"]

        for i in items:
            btn = ctk.CTkButton(frame,text=i)
            btn.pack(pady=10,fill="x",padx=10)

    def table_area(self):

        frame = ctk.CTkFrame(self)
        frame.grid(row=0,column=1,sticky="nsew")

        self.table = LicenseTable(frame)
        self.table.pack(expand=True,fill="both")

    def actions(self):

        frame = ctk.CTkFrame(self,width=200)
        frame.grid(row=0,column=2,sticky="ns")

        btn = ctk.CTkButton(frame,text="Nueva licencia",command=self.new)
        btn.pack(pady=10,fill="x",padx=10)

        btn = ctk.CTkButton(frame,text="Revocar licencia",command=self.revoke)
        btn.pack(pady=10,fill="x",padx=10)

    def refresh(self):

        licenses = get_licenses()
        self.table.load(licenses)

    def new(self):

        NewLicenseForm(self,self.refresh)

    def revoke(self):

        item = self.table.selection()

        if not item:
            return

        token = self.table.item(item)["values"][0]

        revoke(token)

        self.refresh()