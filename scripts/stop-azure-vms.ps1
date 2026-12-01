Write-Host "Libération (deallocate) des VMs Azure pour FinOps..."
az vm deallocate -g rg-pfe-hybride-sujet7 -n CLD-RP-01 --no-wait
az vm deallocate -g rg-pfe-hybride-sujet7 -n CLD-GLPI-01 --no-wait
Write-Host "Commande envoyee : cout compute a 0 $/h des arret complet."
