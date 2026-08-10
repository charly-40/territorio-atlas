import customtkinter as ctk

def message(parent,text):

    win = ctk.CTkToplevel(parent)
    win.geometry("300x150")

    label = ctk.CTkLabel(win,text=text)
    label.pack(pady=20)

    btn = ctk.CTkButton(win,text="OK",command=win.destroy)
    btn.pack(pady=10)