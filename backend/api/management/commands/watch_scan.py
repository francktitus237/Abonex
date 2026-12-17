"""Veille planifiée : recalcule les opportunités d'économies
pour chaque espace et crée une notification serveur (+
e-mail au propriétaire si SMTP configuré) pour chaque
NOUVELLE économie détectée — jamais de doublon grâce à la
clé `sub_id:provider:plan` stockée dans `data`.

Planification :
- Linux/macOS (cron, toutes les 6 h) :
    0 */6 * * * cd /app/backend && venv/bin/python manage.py watch_scan
- Windows (Planificateur de tâches) :
    schtasks /create /tn "Abonex WatchScan" /sc hourly ^
      /tr "C:\\...\\venv\\Scripts\\python.exe manage.py watch_scan"

Options : --all (tous les espaces, défaut) ou --workspace ID.
"""
from django.core.management.base import BaseCommand
from django.core.mail import send_mail

from api.models import (
    AppNotification, Profile, Subscription, Workspace,
)
from api.views import _watch_opportunities


class Command(BaseCommand):
    help = (
        "Recalcule la veille tarifaire de chaque espace et "
        "notifie les nouvelles économies détectées."
    )

    def add_arguments(self, parser):
        parser.add_argument("--workspace", type=int)
        parser.add_argument(
            "--email",
            action="store_true",
            help="Envoie aussi un e-mail aux propriétaires.",
        )

    def handle(self, *args, **options):
        qs = Workspace.objects.all()
        if options["workspace"]:
            qs = qs.filter(pk=options["workspace"])
        total_alerts = 0
        for ws in qs:
            subs = Subscription.objects.filter(
                workspace=ws,
                archived_at__isnull=True,
            ).exclude(cycle="once").exclude(category="payroll")
            opportunities = _watch_opportunities(ws, list(subs))

            # Clés déjà notifiées → zéro doublon entre deux scans.
            known = {
                n.data.get("key")
                for n in AppNotification.objects.filter(
                    workspace=ws, kind="market_alert"
                ).only("data")
            }
            new = []
            for opp in opportunities:
                offer = opp["best_offer"]
                key = (
                    f"{opp['subscription_id']}:"
                    f"{offer['provider']}:{offer['label']}"
                )
                if key in known:
                    continue
                notif = AppNotification.objects.create(
                    workspace=ws,
                    kind="market_alert",
                    title=(
                        f"Économie possible : {opp['subscription']}"
                    ),
                    body=(
                        f"{offer['provider']} {offer['label']} à "
                        f"{offer['monthly']} {opp['currency']}/mois "
                        f"au lieu de {opp['current_monthly']} — "
                        f"soit {opp['saving_yearly']} "
                        f"{opp['currency']}/an."
                    ),
                    data={
                        "key": key,
                        "subscription_id": opp["subscription_id"],
                        "saving_monthly": opp["saving_monthly"],
                    },
                )
                new.append(notif)
            if new and options["email"]:
                self._email_owners(ws, new)
            total_alerts += len(new)
            if new:
                self.stdout.write(
                    f"{ws.name} : {len(new)} nouvelle(s) alerte(s)."
                )
        self.stdout.write(
            self.style.SUCCESS(
                f"Veille terminée — {total_alerts} alerte(s) créée(s)."
            )
        )

    def _email_owners(self, ws, notifications):
        """E-mail récap aux propriétaires de l'espace (SMTP
        configuré ; silencieux sinon)."""
        owners = Profile.objects.filter(
            workspace=ws, role="owner"
        ).select_related("user")
        recipients = [
            p.user.email for p in owners if p.user.email
        ]
        if not recipients:
            return
        lines = [
            f"• {n.title} — {n.body}" for n in notifications
        ]
        try:
            send_mail(
                subject=(
                    f"Abonex — {len(notifications)} économie(s) "
                    f"détectée(s)"
                ),
                message=(
                    "La veille Abonex a trouvé de nouvelles "
                    "offres moins chères :\n\n"
                    + "\n".join(lines)
                    + "\n\nOuvrez l'app → Économies & veille."
                ),
                from_email=None,
                recipient_list=recipients,
                fail_silently=True,
            )
        except Exception:
            pass
