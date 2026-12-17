from django.contrib.auth.models import User
from rest_framework import serializers

from .models import (
    AppNotification, Attachment, Budget, Department, Employee,
    Income, MarketOffer, Membership, PartnerOffer, Payment,
    PayrollItem, Subscription, Supplier, SwitchRequest, Webhook,
    Workspace,
)


class WorkspaceSerializer(serializers.ModelSerializer):
    id = serializers.CharField(read_only=True)

    class Meta:
        model = Workspace
        fields = [
            "id", "name", "kind", "country", "default_currency",
            "extra_currencies", "configured",
        ]
        read_only_fields = ["id", "name"]


class WorkspaceBudgetSerializer(serializers.ModelSerializer):
    monthly_budget = serializers.DecimalField(
        max_digits=14, decimal_places=2, min_value=0, allow_null=True,
    )

    class Meta:
        model = Workspace
        fields = [
            "name", "kind", "country", "default_currency",
            "extra_currencies", "configured", "monthly_budget",
            "legal_name", "tax_id", "sector", "size",
            "approval_threshold",
            "plan",
        ]
        read_only_fields = ["kind", "configured"]


class UserSerializer(serializers.ModelSerializer):
    """Forme exacte attendue par l'app Flutter :
    {id, email, role, first_name, last_name, language, workspace}."""

    id = serializers.CharField(read_only=True)
    role = serializers.CharField(source="profile.role")
    language = serializers.CharField(source="profile.language")
    workspace = WorkspaceSerializer(source="profile.workspace")
    avatar_url = serializers.SerializerMethodField()
    membership_id = serializers.SerializerMethodField()
    custom_permissions = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            "id", "email", "role", "first_name", "last_name",
            "language", "workspace", "avatar_url",
            "membership_id", "custom_permissions",
        ]
        read_only_fields = [
            "id", "email", "first_name", "last_name", "workspace",
            "avatar_url", "membership_id", "custom_permissions",
        ]

    def get_membership_id(self, obj):
        """Membership actif du user sur l'espace de la requête —
        nécessaire pour PATCH /memberships/<id>/permissions/."""
        request = self.context.get("request")
        ws = getattr(
            getattr(request, "user", None), "profile", None
        )
        ws = getattr(ws, "workspace", None)
        if ws is None:
            return None
        m = Membership.objects.filter(
            user=obj, workspace=ws, status="active"
        ).first()
        return m.pk if m else None

    def get_custom_permissions(self, obj):
        """Capacités additionnelles du membership (rôles
        personnalisés) — CSV exposé au propriétaire."""
        request = self.context.get("request")
        ws = getattr(
            getattr(request, "user", None), "profile", None
        )
        ws = getattr(ws, "workspace", None)
        if ws is None:
            return ""
        m = Membership.objects.filter(
            user=obj, workspace=ws, status="active"
        ).first()
        return m.custom_permissions if m else ""

    def get_avatar_url(self, obj):
        """URL absolue de la photo — le mobile l'affiche telle
        quelle (aucune recomposition de domaine à faire côté app).
        Un utilisateur sans Profile (compte créé hors app) ne doit
        pas lever RelatedObjectDoesNotExist → 500."""
        avatar = getattr(getattr(obj, "profile", None), "avatar", None)
        if not avatar:
            return None
        request = self.context.get("request")
        return (
            request.build_absolute_uri(avatar.url)
            if request is not None
            else avatar.url
        )

    def update(self, instance, validated_data):
        profile_data = validated_data.get("profile", {})
        role = profile_data.get("role")
        if role is not None:
            instance.profile.role = role
        language = profile_data.get("language")
        if language is not None:
            instance.profile.language = language
        if role is not None or language is not None:
            instance.profile.save()
        return instance


class SubscriptionSerializer(serializers.ModelSerializer):
    provider_country = serializers.SerializerMethodField()
    provider_flag = serializers.SerializerMethodField()
    country_flag = serializers.SerializerMethodField()

    class Meta:
        model = Subscription
        fields = [
            "id",
            "name",
            "provider",
            "provider_country",
            "provider_flag",
            "country",
            "country_flag",
            "description",
            "category",
            "amount",
            "currency",
            "start_date",
            "next_due_date",
            "due_time",
            "end_date",
            "cycle",
            "status",
            "is_shared",
            "payment_url",
            "department",
            "assignee",
            "notice_period_days",
        ]
        read_only_fields = [
            "id", "provider_country", "provider_flag", "country_flag",
        ]

    def _provider_origin(self, obj):
        from .catalog import provider_origin

        return provider_origin(obj.provider) or provider_origin(obj.name)

    def get_provider_country(self, obj):
        return self._provider_origin(obj) or ""

    def get_provider_flag(self, obj):
        from .catalog import flag_emoji

        return flag_emoji(self._provider_origin(obj))

    def get_country_flag(self, obj):
        from .catalog import flag_emoji

        # Pays choisi par l'utilisateur ; à défaut celui du workspace.
        return flag_emoji(obj.country or obj.workspace.country)

    def to_representation(self, instance):
        data = super().to_representation(instance)
        # Les anciens enregistrements n'ont pas de pays : on sert
        # celui du workspace pour que l'app ait toujours un drapeau.
        if not data.get("country"):
            data["country"] = instance.workspace.country or ""
        return data


class DepartmentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Department
        fields = ["id", "name", "manager", "created_at"]
        read_only_fields = ["id", "created_at"]


class BudgetSerializer(serializers.ModelSerializer):
    """Budget par catégorie OU par département — exactement
    l'un des deux champs doit être renseigné."""

    class Meta:
        model = Budget
        fields = [
            "id", "department", "category", "amount",
            "alert_threshold", "created_at",
        ]
        read_only_fields = ["id", "created_at"]

    def validate(self, attrs):
        department = attrs.get("department")
        category = attrs.get("category", "")
        if bool(department) == bool(category):
            raise serializers.ValidationError(
                "Renseignez un département OU une catégorie."
            )
        return attrs


class AttachmentSerializer(serializers.ModelSerializer):
    """Justificatif — file_url absolu (comme avatar_url) pour que
    l'app ouvre le document sans reconstruire l'URL."""

    file_url = serializers.SerializerMethodField()

    class Meta:
        model = Attachment
        fields = [
            "id", "subscription", "payment", "name", "file",
            "file_url", "uploaded_by", "created_at",
        ]
        read_only_fields = ["id", "file_url", "uploaded_by", "created_at"]

    def get_file_url(self, obj):
        request = self.context.get("request")
        return (
            request.build_absolute_uri(obj.file.url)
            if request is not None
            else obj.file.url
        )


class WebhookSerializer(serializers.ModelSerializer):
    """Webhook sortant (étude Phase 4)."""

    class Meta:
        model = Webhook
        fields = [
            "id", "url", "secret", "events", "active",
            "created_at",
        ]
        read_only_fields = ["id", "created_at"]


class SupplierSerializer(serializers.ModelSerializer):
    """Fournisseur/contrat (étude §E1)."""

    class Meta:
        model = Supplier
        fields = [
            "id", "name", "contact", "phone", "email",
            "payment_method", "payment_terms_days",
            "notice_period_days", "notes", "created_at",
        ]
        read_only_fields = ["id", "created_at"]


class PayrollItemSerializer(serializers.ModelSerializer):
    """Élément de paie — prime, avance, retenue, heures supp."""

    class Meta:
        model = PayrollItem
        fields = [
            "id", "employee", "kind", "label", "amount",
            "period", "created_at",
        ]
        read_only_fields = ["id", "created_at"]


class EmployeeSerializer(serializers.ModelSerializer):
    """Employé d'un espace entreprise — l'abonnement payroll
    généré n'est PAS exposé ici, il vit dans /subscriptions/."""

    class Meta:
        model = Employee
        fields = [
            "id", "name", "position", "salary", "currency",
            "pay_day", "active", "created_at",
            "hire_date", "contract", "department", "payment_info",
            "user",
        ]
        read_only_fields = ["id", "created_at"]


class PaymentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Payment
        fields = [
            "id", "amount", "amount_paid", "method", "reference",
            "status", "approved_by", "rejection_reason",
            "due_date", "paid_at",
        ]
        read_only_fields = fields


class IncomeSerializer(serializers.ModelSerializer):
    """Source de revenu — sert au rapprochement charges/revenus
    de l'analyse intelligente (reste à vivre réel)."""

    class Meta:
        model = Income
        fields = [
            "id", "name", "amount", "currency", "cycle",
            "active", "created_at",
        ]
        read_only_fields = ["id", "created_at"]


class PartnerOfferSerializer(serializers.ModelSerializer):
    """Offre partenaire (vacances, séjours, mieux-vivre)."""

    class Meta:
        model = PartnerOffer
        fields = [
            "id", "title", "kind", "partner", "description",
            "price", "currency", "url", "country", "created_at",
        ]
        read_only_fields = ["id", "created_at"]


class SwitchRequestSerializer(serializers.ModelSerializer):
    """Demande de migration de fournisseur — steps = checklist
    [{label, done}] générée à la création, letter = résiliation
    type prête à envoyer."""

    subscription_name = serializers.CharField(
        source="subscription.name", read_only=True
    )
    subscription_provider = serializers.CharField(
        source="subscription.provider", read_only=True
    )

    class Meta:
        model = SwitchRequest
        fields = [
            "id", "subscription", "subscription_name",
            "subscription_provider", "target_provider",
            "target_plan", "target_amount", "target_currency",
            "status", "steps", "letter", "created_by",
            "created_at", "updated_at",
        ]
        read_only_fields = [
            "id", "subscription_name", "subscription_provider",
            "steps", "letter", "created_by", "created_at",
            "updated_at",
        ]


class MarketOfferSerializer(serializers.ModelSerializer):
    """Offre tarifaire du marché — poussée par les partenaires
    ou importée, lue par la veille en priorité sur CATALOG."""

    class Meta:
        model = MarketOffer
        fields = [
            "id", "provider", "plan_label", "category", "amount",
            "currency", "cycle", "countries", "url", "source",
            "active", "fetched_at",
        ]
        read_only_fields = ["id", "fetched_at"]


class AppNotificationSerializer(serializers.ModelSerializer):
    """Notification serveur (alerte économie, info métier)."""

    class Meta:
        model = AppNotification
        fields = [
            "id", "kind", "title", "body", "data",
            "read_at", "created_at",
        ]
        read_only_fields = fields
